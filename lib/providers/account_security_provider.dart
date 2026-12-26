import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/account_security.dart';
import '../services/backend_api_service.dart';
import '../utils/retention_cutoff.dart';

enum AccountSecurityLoad { signedOut, loading, ready, unsupported, unavailable }

enum AccountSecuritySignOutResult {
  completed,
  failed,
  uncertain,

  /// Another account, or a newer sign-in that still works, is here now. The
  /// answer is not about it: nothing is signed out and nothing is said.
  superseded,
}

typedef AccountSecurityFetch = Future<Map<String, dynamic>> Function();
typedef AccountSecurityLifetimeUpdate = Future<void> Function(String lifetime);
typedef AccountSecuritySignOut = Future<void> Function();
typedef AccountSecurityNoticesUpdate = Future<Object?> Function(bool enabled);
typedef AccountSecurityRetentionUpdate = Future<Object?> Function(int? days);

/// The rows whose choice is sent and read back on its own.
enum _Row { signInNotices, activityRetention }

class AccountSecurityHttpException implements Exception {
  const AccountSecurityHttpException(this.statusCode);

  final int statusCode;
}

/// Owns the sole Settings read of `/api/account/security`.
class AccountSecurityProvider extends ChangeNotifier {
  AccountSecurityProvider({
    BackendApiService? api,
    AccountSecurityFetch? fetch,
    AccountSecurityLifetimeUpdate? updateLifetime,
    AccountSecuritySignOut? signOutEverywhere,
    AccountSecurityNoticesUpdate? updateSignInNotices,
    AccountSecurityRetentionUpdate? updateActivityRetention,
  })  : _api = api,
        _updateNoticesOverride = updateSignInNotices,
        _updateRetentionOverride = updateActivityRetention,
        _fetchOverride = fetch,
        _updateLifetimeOverride = updateLifetime,
        _signOutOverride = signOutEverywhere;

  final BackendApiService? _api;
  final AccountSecurityFetch? _fetchOverride;
  final AccountSecurityLifetimeUpdate? _updateLifetimeOverride;
  final AccountSecuritySignOut? _signOutOverride;
  final AccountSecurityNoticesUpdate? _updateNoticesOverride;
  final AccountSecurityRetentionUpdate? _updateRetentionOverride;

  String? _accountId;
  int? _sessionEpoch;
  int _generation = 0;
  AccountSecurityModel? _model;
  AccountSecurityLoad _status = AccountSecurityLoad.signedOut;
  bool _readFailed = false;
  bool _changeFailed = false;
  bool _noticesChangeFailed = false;
  bool _retentionChangeFailed = false;
  bool _retentionLimited = false;
  // The last read that had started when a change failed. Only a later one may
  // take its failure line away.
  int _changeFailedAt = 0;
  int _noticesFailedAt = 0;
  int _retentionFailedAt = 0;
  // Rows whose accepted or refused change could not be read back.
  final Set<_Row> _unread = <_Row>{};
  bool _disposed = false;
  int _reads = 0;
  bool _signingOut = false;
  bool _signOutFailed = false;
  int _signOutRun = 0;

  String? get accountId => _accountId;
  int get generation => _generation;
  AccountSecurityModel? get model => _model;
  AccountSecurityLoad get status => _status;
  bool get isLoading => _status == AccountSecurityLoad.loading;
  bool get isUnavailable => _status == AccountSecurityLoad.unavailable;
  bool get readFailed => _readFailed;
  bool get changeFailed => _changeFailed;
  bool get noticesChangeFailed => _noticesChangeFailed;
  bool get retentionChangeFailed => _retentionChangeFailed;

  /// The server refused another shorter choice for now.
  bool get retentionLimited => _retentionLimited;

  /// The answer after a change of this row could not be read.
  bool get noticesReadFailed => _unread.contains(_Row.signInNotices);
  bool get retentionReadFailed => _unread.contains(_Row.activityRetention);

  /// What this device may prune its own history before, or null. Only an answer
  /// just given for this account, with a choice the server says is in force,
  /// counted from the server's own time.
  DateTime? get retentionCutoffInForce {
    final accountId = _accountId;
    final retention = _model?.activityRetention;
    if (accountId == null ||
        retention == null ||
        retention.effectiveFrom != null ||
        _status != AccountSecurityLoad.ready ||
        _readFailed ||
        (_api != null && !_isApiSessionFor(accountId))) {
      return null;
    }
    final days = retention.days;
    final asOf = retention.asOf;
    return days == null || asOf == null ? null : retentionCutoff(days, asOf);
  }

  /// A "Sign out everywhere" is under way, whichever screen started it.
  bool get isSigningOut => _signingOut;

  /// The last "Sign out everywhere" did not happen. A page opened while it ran
  /// says so too; the next opening starts clean.
  bool get signOutFailed => _signOutFailed;
  bool get hasSessionControls =>
      _status == AccountSecurityLoad.ready &&
      _model?.hasSessionControls == true;

  void _clearChangeFailures() {
    _changeFailed = false;
    _noticesChangeFailed = false;
    _retentionChangeFailed = false;
    _retentionLimited = false;
    _unread.clear();
  }

  /// A successful read takes away what failed before it started.
  void _clearFailuresBefore(int read) {
    if (read > _changeFailedAt) _changeFailed = false;
    if (read > _noticesFailedAt) _noticesChangeFailed = false;
    if (read > _retentionFailedAt) {
      _retentionChangeFailed = false;
      _retentionLimited = false;
    }
    _unread.clear();
  }

  /// Binds to a real signed-in account token. The session epoch also refreshes
  /// a same-account replacement token without retaining a previous answer.
  void bindAccount({
    required String? accountId,
    required bool isSignedIn,
    required bool hasAccountToken,
    int? sessionEpoch,
  }) {
    final id = (accountId ?? '').trim();
    final next = isSignedIn && hasAccountToken && id.isNotEmpty ? id : null;
    if (next == _accountId && sessionEpoch == _sessionEpoch) return;

    final accountChanged = next != _accountId;
    _generation++;
    _accountId = next;
    _sessionEpoch = sessionEpoch;
    _readFailed = false;
    if (accountChanged || next == null) {
      _model = null;
      _clearChangeFailures();
    }
    if (accountChanged) _releaseSignOut();
    _status = next == null
        ? AccountSecurityLoad.signedOut
        : _model == null
            ? AccountSecurityLoad.loading
            : AccountSecurityLoad.ready;
    _notifyLater();
    if (next != null) {
      final boundGeneration = _generation;
      scheduleMicrotask(() {
        if (!_disposed && boundGeneration == _generation) {
          unawaited(refresh());
        }
      });
    }
  }

  Future<void> refresh() => _load(preserveCurrentOnReadFailure: false);

  /// The security page opened again. The last answer stays until the new one
  /// is here.
  Future<void> reread() {
    if (!_signingOut) _signOutFailed = false;
    return isLoading
        ? Future.value()
        : _load(preserveCurrentOnReadFailure: true);
  }

  /// The app came back: another device may have changed the answer.
  Future<void> refreshOnResume() =>
      isLoading ? Future.value() : _load(preserveCurrentOnReadFailure: true);

  Future<void> retry() => refresh();

  /// Reads again for a row whose change could not be read back; the last answer
  /// stays on the other rows.
  Future<void> retryRow() => reread();

  Future<void> _load({
    required bool preserveCurrentOnReadFailure,
    _Row? row,
  }) async {
    void failedRead() {
      _status = AccountSecurityLoad.ready;
      // After a change the line belongs to that change's row.
      if (row == null) {
        _readFailed = true;
      } else {
        _unread.add(row);
      }
    }

    final accountId = _accountId;
    if (accountId == null) return;
    final generation = _generation;
    if (_api != null && !_isApiSessionFor(accountId)) {
      _clearForSignedOut();
      return;
    }

    final read = ++_reads;
    if (_model == null || _readFailed) _status = AccountSecurityLoad.loading;
    _notify();
    try {
      final response = await (_fetchOverride ??
          (_api ?? BackendApiService()).getAccountSecurity)();
      if (read != _reads || !_requestIsCurrent(accountId, generation)) return;
      final parsed = AccountSecurityModel.tryParse(response);
      if (parsed == null) {
        if (preserveCurrentOnReadFailure && _model != null) {
          failedRead();
        } else {
          _model = null;
          _status = AccountSecurityLoad.unavailable;
          _readFailed = true;
        }
      } else {
        _model = parsed;
        _status = AccountSecurityLoad.ready;
        _readFailed = false;
        _clearFailuresBefore(read);
      }
    } catch (error) {
      if (read != _reads || !_requestIsCurrent(accountId, generation)) return;
      final statusCode = _statusCode(error);
      if (statusCode == 404) {
        // This server does not have the feature: nothing failed, nothing shown.
        _model = null;
        _status = AccountSecurityLoad.unsupported;
        _readFailed = false;
      } else if (preserveCurrentOnReadFailure && _model != null) {
        failedRead();
      } else {
        _model = null;
        _status = AccountSecurityLoad.unavailable;
        _readFailed = true;
      }
      if (kDebugMode) {
        final detail = statusCode == null ? '' : ', HTTP $statusCode';
        debugPrint(
          'AccountSecurityProvider.refresh failed (${error.runtimeType}$detail)',
        );
      }
    }
    _notify();
  }

  Future<bool> setSessionLifetime(AccountSessionLifetime lifetime) async {
    final accountId = _accountId;
    if (accountId == null || !hasSessionControls) return false;
    final generation = _generation;
    if (!_accountStillCurrent(accountId, generation)) {
      _clearForSignedOut();
      return false;
    }
    final before = _model;
    _changeFailed = false;
    _readFailed = false;
    _notify();

    try {
      final value = switch (lifetime) {
        AccountSessionLifetime.standard => 'standard',
        AccountSessionLifetime.oneDay => '1d',
      };
      await (_updateLifetimeOverride ??
          (value) async {
            await (_api ?? BackendApiService())
                .updateAccountSessionLifetime(lifetime: value);
          })(value);
      if (!_requestIsCurrent(accountId, generation)) return false;
      await _load(preserveCurrentOnReadFailure: true);
      return true;
    } catch (_) {
      if (!_requestIsCurrent(accountId, generation)) return false;
      await _load(preserveCurrentOnReadFailure: true);
      if (!_requestIsCurrent(accountId, generation)) return false;
      if (_model?.sessions == null || _sameSettings(before, _model)) {
        _changeFailed = true;
        _changeFailedAt = _reads;
        _notify();
        return false;
      }
      return true;
    }
  }

  Future<bool> setSignInNotices(bool enabled) => _change(
        row: _Row.signInNotices,
        offered: () => _model?.signInNotices != null,
        send: () {
          final override = _updateNoticesOverride;
          if (override != null) return override(enabled);
          return (_api ?? BackendApiService())
              .updateAccountSignInNotices(enabled: enabled);
        },
        took: () => _model?.signInNotices?.enabled == enabled,
        clear: () => _noticesChangeFailed = false,
        failed: (_) {
          _noticesChangeFailed = true;
          _noticesFailedAt = _reads;
        },
      );

  /// [days] null keeps everything until the account is deleted.
  Future<bool> setActivityRetention(int? days) => _change(
        row: _Row.activityRetention,
        offered: () => _model?.activityRetention != null,
        send: () {
          final override = _updateRetentionOverride;
          if (override != null) return override(days);
          return (_api ?? BackendApiService())
              .updateAccountActivityRetention(days: days);
        },
        took: () {
          final retention = _model?.activityRetention;
          return retention != null && retention.days == days;
        },
        clear: () {
          _retentionChangeFailed = false;
          _retentionLimited = false;
        },
        failed: (statusCode) {
          _retentionChangeFailed = true;
          _retentionFailedAt = _reads;
          _retentionLimited = statusCode == 429;
        },
      );

  /// Takes the block a change answered with as the new truth. A read that
  /// started before it is dropped.
  void _accept(_Row row, Object? response) {
    final data = response is Map ? response['data'] : null;
    final name = row.name;
    final raw = data is Map ? data[name] : null;
    final model = _model;
    if (raw is! Map || model == null) return;
    final json = Map<String, dynamic>.from(raw);
    final notices =
        row == _Row.signInNotices ? AccountSignInNotices.tryParse(json) : null;
    final retention = row == _Row.activityRetention
        ? AccountActivityRetention.tryParse(json)
        : null;
    if (notices == null && retention == null) return;
    _reads++;
    _status = AccountSecurityLoad.ready;
    _model = AccountSecurityModel(
      sessions: model.sessions,
      signInNotices: notices ?? model.signInNotices,
      activityRetention: retention ?? model.activityRetention,
      twoFactor: model.twoFactor,
    );
    _notify();
  }

  /// Sends one choice and reads the answer again. A send that failed is a
  /// failed change unless the server shows the choice anyway.
  Future<bool> _change({
    required _Row row,
    required bool Function() offered,
    required Future<Object?> Function() send,
    required bool Function() took,
    required VoidCallback clear,
    required void Function(int? statusCode) failed,
  }) async {
    final accountId = _accountId;
    if (accountId == null ||
        _status != AccountSecurityLoad.ready ||
        !offered()) {
      return false;
    }
    final generation = _generation;
    if (!_accountStillCurrent(accountId, generation)) {
      _clearForSignedOut();
      return false;
    }
    clear();
    _unread.remove(row);
    _notify();
    int? statusCode;
    var sent = true;
    Object? response;
    try {
      response = await send();
    } catch (error) {
      sent = false;
      statusCode = _statusCode(error);
    }
    if (!_requestIsCurrent(accountId, generation)) return false;
    if (sent) _accept(row, response);
    await _load(preserveCurrentOnReadFailure: true, row: row);
    if (!_requestIsCurrent(accountId, generation)) return false;
    if (sent || took()) return true;
    failed(statusCode);
    _notify();
    return false;
  }

  Future<AccountSecuritySignOutResult> signOutEverywhere() async {
    // A second send would be answered as signed out and read as unclear.
    if (_signingOut) return AccountSecuritySignOutResult.superseded;
    _signingOut = true;
    _signOutFailed = false;
    final run = ++_signOutRun;
    _notify();
    try {
      final result = await _signOutEverywhereOnce();
      if (run == _signOutRun) {
        _signOutFailed = result == AccountSecuritySignOutResult.failed;
      }
      return result;
    } finally {
      if (run == _signOutRun) {
        _signingOut = false;
        _notify();
      }
    }
  }

  void _releaseSignOut() {
    _signOutRun++;
    _signingOut = false;
    _signOutFailed = false;
  }

  Future<AccountSecuritySignOutResult> _signOutEverywhereOnce() async {
    final accountId = _accountId;
    final generation = _generation;
    final apiEpoch = _api?.authSessionEpoch;
    final apiAccountKey = _api?.authAccountKey;
    if (accountId == null || !hasSessionControls) {
      return AccountSecuritySignOutResult.failed;
    }
    if (!_accountStillCurrent(accountId, generation)) {
      _clearForSignedOut();
      return AccountSecuritySignOutResult.failed;
    }
    AccountSecuritySignOutResult outcome;
    try {
      await (_signOutOverride ??
          () async {
            await (_api ?? BackendApiService()).signOutEverywhere();
          })();
      outcome = AccountSecuritySignOutResult.completed;
    } catch (error) {
      outcome = const {400, 404, 429, 503}.contains(_statusCode(error))
          ? AccountSecuritySignOutResult.failed
          : AccountSecuritySignOutResult.uncertain;
    }
    final credentialReplaced = generation != _generation ||
        (_api != null &&
            (apiEpoch != _api.authSessionEpoch ||
                apiAccountKey != _api.authAccountKey));
    if (!credentialReplaced) return outcome;

    // Another account: neither the answer nor its own 401 is about the account
    // that asked, so nothing may follow from either. No account at all is not
    // another one; the check below still decides then.
    bool anotherAccount() {
      final bound = _accountId;
      final live = _api?.pendingAuthAccountKey ?? '';
      return (bound != null && bound != accountId) ||
          (live.isNotEmpty && live != apiAccountKey);
    }

    if (anotherAccount()) return AccountSecuritySignOutResult.superseded;

    // With the session gone the server cannot be asked, and there is nobody
    // else to protect: the sign-out's own answer counts.
    bool cleared() =>
        _api != null &&
        !_api.hasAuthSession &&
        !_api.hasPendingAccountSwitch &&
        !anotherAccount();
    AccountSecuritySignOutResult own() =>
        outcome == AccountSecuritySignOutResult.failed
            ? AccountSecuritySignOutResult.uncertain
            : outcome;
    if (cleared()) return own();

    // The current credential, even when Settings has not rebound yet, decides
    // whether this device can still use the account. Never sign it out by guess.
    try {
      await (_fetchOverride ??
          (_api ?? BackendApiService()).getAccountSecurity)();
      if (cleared()) return own();
      return outcome == AccountSecuritySignOutResult.completed ||
              anotherAccount()
          ? AccountSecuritySignOutResult.superseded
          : AccountSecuritySignOutResult.failed;
    } catch (error) {
      if (cleared()) return own();
      return _statusCode(error) == 401 && !anotherAccount()
          ? outcome
          : AccountSecuritySignOutResult.superseded;
    }
  }

  bool _sameSettings(AccountSecurityModel? a, AccountSecurityModel? b) {
    final left = a?.sessions;
    final right = b?.sessions;
    return left?.lifetime == right?.lifetime &&
        left?.pendingLifetime == right?.pendingLifetime &&
        left?.pendingFrom == right?.pendingFrom;
  }

  int? _statusCode(Object error) => switch (error) {
        BackendApiRequestException(:final statusCode) => statusCode,
        AccountSecurityHttpException(:final statusCode) => statusCode,
        _ => null,
      };

  bool _accountStillCurrent(String accountId, int generation) =>
      !_disposed &&
      generation == _generation &&
      accountId == _accountId &&
      (_api == null || _isApiSessionFor(accountId));

  bool _requestIsCurrent(String accountId, int generation) {
    if (_disposed || generation != _generation || accountId != _accountId) {
      return false;
    }
    if (_api != null && !_isApiSessionFor(accountId)) {
      _clearForSignedOut();
      return false;
    }
    return true;
  }

  bool _isApiSessionFor(String accountId) =>
      _api?.hasAuthSession == true &&
      _api?.hasPendingAccountSwitch == false &&
      _api?.authAccountKey == accountId;

  void _clearForSignedOut() {
    _generation++;
    _releaseSignOut();
    _accountId = null;
    _sessionEpoch = null;
    _model = null;
    _status = AccountSecurityLoad.signedOut;
    _readFailed = false;
    _clearChangeFailures();
    _notify();
  }

  void _notifyLater() => scheduleMicrotask(_notify);

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
