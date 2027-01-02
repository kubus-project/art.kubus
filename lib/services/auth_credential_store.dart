import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_gating_service.dart';

class CredentialCleanupResult {
  const CredentialCleanupResult(
      {required this.complete, required this.restartBlocked});
  final bool complete;
  final bool restartBlocked;
}

/// Authentication persistence only. Native credentials use the OS-backed
/// plugin; browser sessions are memory-only. No preference contains a new token.
/// The non-secret logout marker prevents restoring a credential whose deletion
/// failed. All secret IO is serialized, including late platform completions.
class AuthCredentialStore {
  AuthCredentialStore({
    bool? web,
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences> Function()? preferences,
  })  : _web = web ?? kIsWeb,
        _secure = secureStorage ?? const FlutterSecureStorage(),
        _preferences = preferences ?? SharedPreferences.getInstance;

  static const revokedKey = 'auth_credentials_revoked_v1';
  final bool _web;
  final FlutterSecureStorage _secure;
  final Future<SharedPreferences> Function() _preferences;
  Future<void>? _tail;
  int _generation = 0;
  bool _revoked = false;
  final Map<String, String> _memory = {};
  // Separate from login authority: a closure status receipt must survive logout.
  // Native: OS-backed secure storage. Browser: TAB MEMORY ONLY. The current web
  // plugin stores an exportable key alongside ciphertext in localStorage, so the
  // bearer capability is never persisted there (nor in any other web storage).
  // A reload loses the receipt; the server stays authoritative: a committed
  // closure removes the account (sign-in then fails), an uncommitted one leaves
  // the account intact and the user can simply try again.
  static const closureReceiptKey = 'account_closure_status_receipt_v1';
  static const _refusedKey = 'account_closure_refused_v1';
  String? _refused;
  bool get receiptCleanupPending => _refused != null;

  String _receiptId(String raw) => sha256.convert(utf8.encode(raw)).toString();

  String? _webClosureReceipt;
  bool get closureReceiptPersistenceAvailable => true;

  Future<void> saveClosureReceipt(String receipt) => _run((_) async {
        if (_web) {
          _webClosureReceipt = receipt;
          return;
        }
        await _secure.write(key: closureReceiptKey, value: receipt);
        if (await _secure.read(key: closureReceiptKey) != receipt) {
          throw StateError('Closure receipt storage unavailable');
        }
        // Never allow a fresh DELETE to inherit an earlier refusal.
        if ((_refused ?? await _secure.read(key: _refusedKey)) != null) {
          await _secure.delete(key: _refusedKey);
          if (await _secure.read(key: _refusedKey) != null) {
            throw StateError('Closure cleanup pending');
          }
          _refused = null;
        }
      });

  Future<String?> readClosureReceipt() => _run((_) async {
        if (_web) return _webClosureReceipt;
        final raw = await _secure.read(key: closureReceiptKey);
        if (raw == null) return null;
        _refused ??= await _secure.read(key: _refusedKey);
        if (_refused != _receiptId(raw)) return raw;
        await _removeRefused();
        return null;
      });

  /// Serialized with preparation. Only an exact match may be removed. When a
  /// newer attempt replaced [raw], [replacement] is restored in the same queue
  /// operation after the newer receipt is removed.
  Future<void> settleClosureReceipt(String raw, {String? replacement}) =>
      _run((_) async {
        if (_web) {
          if (_webClosureReceipt == raw) _webClosureReceipt = replacement;
          return;
        }
        String? stored;
        try {
          stored = await _secure.read(key: closureReceiptKey);
          if (stored != raw) return;
        } catch (_) {
          // Record the refusal now and compare again on the next read.
        }
        _refused = _receiptId(raw);
        try {
          await _secure.write(key: _refusedKey, value: _refused);
          if (await _secure.read(key: _refusedKey) != _refused) {
            throw StateError('Refusal record unavailable');
          }
        } catch (_) {
          // Still try deletion. The refusal remains known in this process.
        }
        if (stored != raw) return;
        try {
          await _secure.delete(key: closureReceiptKey);
          if (await _secure.read(key: closureReceiptKey) != null) return;
          if (replacement != null) {
            await _secure.write(
              key: closureReceiptKey,
              value: replacement,
            );
            if (await _secure.read(key: closureReceiptKey) != replacement) {
              return;
            }
          }
          await _secure.delete(key: _refusedKey);
          _refused = null;
        } catch (_) {
          // A refused operation never becomes pending again.
        }
      });

  /// A late successful DELETE may need its operation receipt back after an
  /// explicit not-found check released it. The serialized read/write touches
  /// only an empty slot or this exact receipt.
  Future<bool> restoreClosureReceiptIfEmpty(
    String raw, {
    String? replacing,
    bool restoreIfMissing = true,
  }) =>
      _run((_) async {
        if (_web) {
          final stored = _webClosureReceipt;
          if (stored == raw) return true;
          if (stored != null && stored != replacing) return false;
          if (stored == null && !restoreIfMissing) return false;
          _webClosureReceipt = raw;
          return true;
        }
        final stored = await _secure.read(key: closureReceiptKey);
        if (stored == raw) return true;
        if (stored != null && stored != replacing) return false;
        if (stored == null && !restoreIfMissing) return false;
        final refused = _refused ?? await _secure.read(key: _refusedKey);
        if (refused != null) {
          await _secure.delete(key: _refusedKey);
          if (await _secure.read(key: _refusedKey) != null) return false;
          _refused = null;
        }
        await _secure.write(key: closureReceiptKey, value: raw);
        if (await _secure.read(key: closureReceiptKey) != raw) {
          throw StateError('Closure receipt storage unavailable');
        }
        return true;
      });

  Future<void> _removeRefused() async {
    try {
      await _secure.delete(key: closureReceiptKey);
      if (await _secure.read(key: closureReceiptKey) != null) return;
      await _secure.delete(key: _refusedKey);
      _refused = null;
    } catch (_) {
      // A refused operation never becomes pending again.
    }
  }

  /// Removes a receipt after a definitive server refusal of a fresh attempt.
  Future<void> clearClosureReceipt() => _run((_) async {
        if (_web) {
          _webClosureReceipt = null;
        } else {
          await _secure.delete(key: closureReceiptKey);
        }
      });

  Iterable<String> get _legacyKeys => {
        ...AuthGatingService.accessTokenKeys,
        ...AuthGatingService.refreshTokenKeys,
      };

  /// A widget test may end with a read still in flight; its zone is gone, so
  /// that read never completes and would hold every later one behind it.
  void discardQueueForTesting() => _tail = null;

  Future<T> _run<T>(Future<T> Function(int generation) operation) {
    final generation = _generation;
    final previous = _tail;
    final result = previous == null
        ? Future<T>.sync(() => operation(generation))
        : previous.then((_) => operation(generation));
    // No timeout inside this chain: a timed-out platform write is not cancelled
    // and must not race a later delete or another account's write.
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<bool> _removePreferences(SharedPreferences prefs) async {
    var complete = true;
    for (final key in _legacyKeys) {
      try {
        if (!await prefs.remove(key)) complete = false;
      } catch (_) {
        complete = false;
      }
    }
    return complete;
  }

  Future<bool> _removeSecure() async {
    var complete = true;
    for (final key in _legacyKeys) {
      try {
        await _secure.delete(key: key);
      } catch (_) {
        complete = false;
      }
    }
    return complete;
  }

  Future<bool> save(String key, String value, {bool Function()? isCurrent}) =>
      _save({key: value}, isCurrent: isCurrent);

  Future<bool> saveSession(String access, String? refresh) {
    _generation += 1;
    return _save({
      'jwt_token': access,
      if (refresh != null && refresh.isNotEmpty) 'refresh_token': refresh
    });
  }

  Future<bool> _save(Map<String, String> values,
          {bool Function()? isCurrent}) =>
      _run((generation) async {
        if (generation != _generation || (isCurrent != null && !isCurrent())) {
          return false;
        }
        final prefs = await _preferences();
        if (generation != _generation) return false;
        // An interrupted save cannot make a partially migrated session active.
        if (!await prefs.setBool(revokedKey, true)) {
          throw StateError('Credential storage unavailable');
        }
        if (!_web) {
          // A new access session cannot inherit a previous account's refresh
          // secret. A response may subsequently supply its own refresh token.
          if (values.containsKey('jwt_token')) {
            await _secure.delete(key: 'refresh_token');
          }
          for (final entry in values.entries) {
            await _secure.write(key: entry.key, value: entry.value);
          }
        }
        final removed = await _removePreferences(prefs);
        final webRemoved = !_web || await _removeSecure();
        if (!removed || !webRemoved) {
          throw StateError('Credential cleanup incomplete');
        }
        if (generation != _generation || (isCurrent != null && !isCurrent())) {
          return false;
        }
        if (!await prefs.setBool(revokedKey, false)) {
          throw StateError('Credential storage unavailable');
        }
        if (generation != _generation) return false;
        _revoked = false;
        if (_web) {
          if (values.containsKey('jwt_token')) _memory.remove('refresh_token');
          _memory.addAll(values);
        }
        return true;
      });

  Future<String?> readAccess() => _run((generation) async {
        if (generation != _generation || _revoked) return null;
        final prefs = await _preferences();
        if (generation != _generation) return null;
        if (prefs.getBool(revokedKey) == true) {
          await _removePreferences(prefs);
          await _removeSecure();
          return null;
        }
        if (_web) {
          // Existing persistent browser credentials are intentionally not
          // imported. A reload requires explicit authentication.
          await _removePreferences(prefs);
          await _removeSecure();
          return generation == _generation ? _memory['jwt_token'] : null;
        }
        // Secure-store read failures never fall back to preference authority.
        String? token;
        try {
          token = await _secure.read(key: 'jwt_token');
        } catch (_) {
          // Do not retain the old weaker duplicate as a recovery authority
          // when secure storage cannot be verified.
          await prefs.setBool(revokedKey, true);
          await _removePreferences(prefs);
          rethrow;
        }
        if (generation != _generation) return null;
        if (token == null || token.isEmpty) {
          final legacy = AuthGatingService.readStoredAccessToken(prefs);
          if (legacy != null && legacy.isNotEmpty) {
            if (!await prefs.setBool(revokedKey, true)) {
              throw StateError('Credential migration unavailable');
            }
            await _secure.write(key: 'jwt_token', value: legacy);
            final refresh = AuthGatingService.readStoredRefreshToken(prefs);
            if (refresh != null && refresh.isNotEmpty) {
              await _secure.write(key: 'refresh_token', value: refresh);
            }
            token = legacy;
          }
        }
        if (!await _removePreferences(prefs)) {
          throw StateError('Credential migration cleanup incomplete');
        }
        if (generation != _generation) return null;
        if (!await prefs.setBool(revokedKey, false)) {
          throw StateError('Credential storage unavailable');
        }
        return generation == _generation ? token : null;
      });

  Future<CredentialCleanupResult> clear() {
    _generation += 1;
    _revoked = true;
    _memory.clear();
    // Persist intent independently of potentially hung secret IO. Reassert it
    // in the serialized cleanup too, after any earlier platform completion.
    final marker = () async {
      try {
        return await (await _preferences()).setBool(revokedKey, true);
      } catch (_) {
        return false;
      }
    }();
    return _run((_) async {
      var restartBlocked = await marker;
      var preferencesRemoved = false;
      try {
        final prefs = await _preferences();
        restartBlocked =
            await prefs.setBool(revokedKey, true) || restartBlocked;
        preferencesRemoved = await _removePreferences(prefs);
      } catch (_) {
        // Independent secure deletion is still required after preference errors.
      }
      final secureRemoved = await _removeSecure();
      return CredentialCleanupResult(
        complete: preferencesRemoved && secureRemoved,
        restartBlocked: restartBlocked,
      );
    });
  }
}
