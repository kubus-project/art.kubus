import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/wallet_utils.dart';
import 'account_cache_store.dart';
import 'institution_storage.dart';

/// The one place that tracks which account this device is signed in as, and
/// announces when that identity changes: a session was cleared (sign-out, a
/// token for another wallet, a suspended or deleted account), a wallet was
/// disconnected, or a token for another account was set.
///
/// Listeners run synchronously when [notifyChanged] is called, before its first
/// await, so account-scoped caches are dropped at the change itself. The
/// device-level records that belong to one account (blocks and reports) are
/// stored under a key scoped to that account, so a returning account finds
/// them again. Other device-level data of the previous account is purged.
abstract final class AccountIdentity {
  static final List<VoidCallback> _listeners = <VoidCallback>[];

  /// Device-level records kept per account. The unscoped keys are the legacy
  /// form; unowned legacy records are discarded without attributing them.
  static const _historyKey = 'artwork_view_history_v1';
  static const _guestHistoryKey = '$_historyKey.guest.local';

  // Keep the guest list outside the account namespace. Legacy entries
  // contain only artwork, marker and time, so no owner can be established.
  static String get viewHistoryKey {
    if (_accountKey.isEmpty) return _guestHistoryKey;
    // Keep distinct ids distinct, including dots in the guest suffix.
    final id = Uri.encodeComponent(_accountKey).replaceAll('.', '%2E');
    return '$_historyKey.$id';
  }

  static const String blockedWalletsKey = 'blocked_wallets_v1';
  static const String reportedPostsKey = 'reported_posts';

  /// Preference keys purged on every identity change: data the previous
  /// account must not leave behind for the next one on this device.
  static const List<String> _purgedKeys = <String>[
    // Artwork view history: what the previous account browsed.
    _historyKey,
    blockedWalletsKey,
    reportedPostsKey,
    // Unowned pre-account history is discarded, never adopted by a new user.
    'user_action_history',
    // How often the previous account opened each screen.
    'screen_visit_counts',
    'screen_last_visit_times',
    // Local collectible and institution stores.
    'collectibles_v1',
    'collectible_series_v1',
    InstitutionStorage.legacyInstitutionsKey,
    InstitutionStorage.institutionsKey,
    'institution_events_v1',
  ];

  /// History and per-event registration records. The guest history survives
  /// sign-out and is purged only on a direct account switch.
  static const List<String> _purgedKeyPrefixes = <String>[
    '$_historyKey.',
    'event_registrations_v1_',
  ];

  /// The session's account id, kept only as a cache and storage scope key (and
  /// to detect a change of account). It is not an identity source: who is
  /// signed in, and whether a record is "mine", is answered by ProfileProvider.
  static String _accountKey = '';

  /// Listeners told when a session starts (no session before, an account now).
  /// The owner of identity needs this one: a start announces nothing through
  /// [notifyChanged] because no previous identity was cleared.
  static final List<VoidCallback> _sessionStartListeners = <VoidCallback>[];

  /// Shared best-effort cleanup of legacy records with no trustworthy owner.
  static Future<void>? _legacyAdoption;

  @visibleForTesting
  static int get listenerCount => _listeners.length;

  /// Cache and storage scope key of the session's account, or empty for a
  /// guest. Session plumbing only: never read it to decide what to display or
  /// who owns something (ask ProfileProvider).
  static String get accountKey => _accountKey;

  /// Records which account the session belongs to. Does not announce a change;
  /// the caller that ends or switches a session calls [notifyChanged] too.
  ///
  /// A key that appears where there was none is a session start. It is announced
  /// to the start listeners, synchronously, whichever path set the token
  /// (a fresh sign-in, or the stored credential restored at launch).
  static void setAccountKey(String key) {
    final previous = _accountKey;
    _accountKey = key.trim();
    AccountCacheStore.bindAccount(_accountKey);
    if (_accountKey.isNotEmpty) unawaited(adoptLegacyRecords(_accountKey));
    if (previous.isEmpty && _accountKey.isNotEmpty) _notifySessionStarted();
  }

  static void addSessionStartListener(VoidCallback listener) {
    if (!_sessionStartListeners.contains(listener)) {
      _sessionStartListeners.add(listener);
    }
  }

  static void removeSessionStartListener(VoidCallback listener) {
    _sessionStartListeners.remove(listener);
  }

  static void _notifySessionStarted() {
    for (final listener in List<VoidCallback>.of(_sessionStartListeners)) {
      try {
        listener();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('AccountIdentity: session-start listener failed: $e');
        }
      }
    }
  }

  /// A preference key for [base] that belongs to one account. Null for a guest,
  /// who has no stored copy of such records.
  static String? scopedKey(String base, {String? accountKey}) {
    final owner = (accountKey ?? _accountKey).trim();
    if (owner.isEmpty) return null;
    final safe = owner.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    return '$base.$safe';
  }

  /// Discards unowned legacy records. Already scoped records remain untouched.
  /// No account is inferred from the first subsequent sign-in.
  static Future<void> adoptLegacyRecords(String key) {
    if (key.trim().isEmpty) return Future<void>.value();
    return _legacyAdoption ??= _discardUnownedLegacyRecords();
  }

  static Future<void> _discardUnownedLegacyRecords() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var complete = true;
      for (final key in const [
        _historyKey,
        blockedWalletsKey,
        reportedPostsKey,
        'user_action_history',
      ]) {
        try {
          if (!await prefs.remove(key)) complete = false;
        } catch (_) {
          complete = false;
        }
      }
      if (!complete) _legacyAdoption = null;
    } catch (_) {
      _legacyAdoption = null;
    }
  }

  /// Reads a stored per-account block set: a JSON list of wallet addresses.
  static Set<String> decodeWalletList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>{};
      return decoded
          .whereType<String>()
          .map((e) => WalletUtils.canonical(e))
          .where((e) => e.isNotEmpty)
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static void addListener(VoidCallback listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  static void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  /// Announces an identity change. Listeners run now; the returned future
  /// completes once the device-level account keys are purged.
  static Future<void> notifyChanged({bool accountSwitch = false}) async {
    notifyListenersChanged();
    await purgeChangedAccount(accountSwitch: accountSwitch);
  }

  /// Invalidates providers synchronously without beginning asynchronous cache
  /// purging. Sign-out uses this before waiting for a serialized credential
  /// cleanup so listeners immediately drop the old identity.
  static void notifyListenersChanged() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      try {
        listener();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('AccountIdentity: listener failed: $e');
        }
      }
    }
  }

  /// Purges device-level account data after identity listeners have been
  /// notified. Callers can serialize this phase after any in-flight local
  /// account commit.
  static Future<void> purgeChangedAccount({bool accountSwitch = false}) async {
    final cacheCleanup = AccountCacheStore.purge();
    await cacheCleanup;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in _purgedKeys) {
        await prefs.remove(key);
      }
      for (final key in prefs.getKeys().toList(growable: false)) {
        if (key == _guestHistoryKey && !accountSwitch) continue;
        // A held purge can run after the next account wrote its own list.
        if (_accountKey.isNotEmpty && key == viewHistoryKey) continue;
        if (_purgedKeyPrefixes.any(key.startsWith)) {
          await prefs.remove(key);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AccountIdentity: purge failed: $e');
      }
    }
  }

  /// Clears the account and the one-time adoption. Tests only.
  @visibleForTesting
  static void resetForTesting() {
    _accountKey = '';
    AccountCacheStore.bindAccount('');
    _legacyAdoption = null;
  }
}
