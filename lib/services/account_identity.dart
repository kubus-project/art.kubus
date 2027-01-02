import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/wallet_utils.dart';
import 'account_cache_store.dart';
import 'institution_storage.dart';

enum AccountCleanupKind { records, session, signOut, reset }

class _PendingAccountCleanup {
  _PendingAccountCleanup(this.kind);

  final Completer<void> _completion = Completer<void>();
  Future<void>? _tail;
  AccountCleanupKind kind;
  Object? _firstError;
  StackTrace? _firstStackTrace;

  Future<void> get future => _completion.future;

  void append(Future<void> Function() cleanup, Object zoneKey) {
    final previous = _tail;
    late final Future<void> operation;
    if (previous == null) {
      try {
        operation = runZoned<Future<void>>(
          cleanup,
          zoneValues: <Object, Object>{zoneKey: this},
        );
      } catch (error, stackTrace) {
        operation = Future<void>.error(error, stackTrace);
      }
    } else {
      operation = previous.then<void>(
        (_) => runZoned<Future<void>>(
          cleanup,
          zoneValues: <Object, Object>{zoneKey: this},
        ),
      );
    }
    _tail = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        _firstError ??= error;
        _firstStackTrace ??= stackTrace;
      },
    );
  }

  void finishWhenStable(void Function() onFinished) {
    final observedTail = _tail ?? Future<void>.value();
    observedTail.then<void>((_) {
      if (!identical(_tail, observedTail)) {
        finishWhenStable(onFinished);
        return;
      }
      onFinished();
      final error = _firstError;
      if (error == null) {
        _completion.complete();
      } else {
        _completion.completeError(
          error,
          _firstStackTrace ?? StackTrace.current,
        );
      }
    });
  }
}

/// The one place that tracks which account this device is signed in as, and
/// announces identity changes, session starts, and a different account taking
/// over.
///
/// Listeners run synchronously when [notifyChanged] is called, before its first
/// await, so account-scoped caches are dropped at the change itself. The
/// device-level records that belong to one account (blocks and reports) are
/// stored under a key scoped to that account, so a returning account finds
/// them again. Other device-level data of the previous account is purged.
abstract final class AccountIdentity {
  static final List<VoidCallback> _listeners = <VoidCallback>[];
  static final List<VoidCallback> _anotherAccountListeners = <VoidCallback>[];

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
    InstitutionStorage.legacyEventsKey,
    InstitutionStorage.eventsKey,
    // Profile preferences have one unscoped compatibility mirror. It belongs
    // to the account that just left and must not hydrate the next session.
    'private_profile',
    'allow_messages',
    'show_activity_status',
    'show_achievements',
    'showAchievements',
    'share_last_visited_location',
    // The last place the Art tab of Community was built around.
    'art_discovery_last_lat',
    'art_discovery_last_lng',
    'show_collection',
  ];

  /// History and per-event registration records. All unowned and scoped
  /// history is discarded with the identity that could have written it.
  static const List<String> _purgedKeyPrefixes = <String>[
    '$_historyKey.',
    'event_registrations_v1_',
  ];

  /// The session's account id, kept only as a cache and storage scope key (and
  /// to detect a change of account). It is not an identity source: who is
  /// signed in, and whether a record is "mine", is answered by ProfileProvider.
  static String _accountKey = '';
  static String _lastNonEmptyAccountKey = '';
  static _PendingAccountCleanup? _pendingCleanup;
  static Future<void>? _interruptedCleanupCheck;
  static bool _interruptedCleanupDone = false;
  static final Object _cleanupZoneKey = Object();

  static int _accountEpoch = 0;

  static int get accountEpoch => _accountEpoch;

  /// Listeners told when a session starts (no session before, an account now).
  /// The owner of identity needs this one: a start announces nothing through
  /// [notifyChanged] because no previous identity was cleared.
  static final List<VoidCallback> _sessionStartListeners = <VoidCallback>[];

  /// Shared best-effort cleanup of legacy records with no trustworthy owner.
  static Future<void>? _legacyAdoption;
  static bool _legacyDiscarded = false;

  @visibleForTesting
  static int get listenerCount => _listeners.length;

  /// Cache and storage scope key of the session's account, or empty for a
  /// guest. Session plumbing only: never read it to decide what to display or
  /// who owns something (ask ProfileProvider).
  static String get accountKey => _accountKey;

  /// Adds a synchronous listener for a different account taking over.
  ///
  /// A guest's first sign-in and a return to the same account do not count.
  static void addAnotherAccountListener(VoidCallback listener) {
    if (!_anotherAccountListeners.contains(listener)) {
      _anotherAccountListeners.add(listener);
    }
  }

  static void removeAnotherAccountListener(VoidCallback listener) {
    _anotherAccountListeners.remove(listener);
  }

  /// Records which account the session belongs to. Ordinary identity-change
  /// listeners are notified by [notifyChanged]; a different non-empty account
  /// is announced here, synchronously, to another-account listeners.
  ///
  /// A key that appears where there was none is a session start. It is announced
  /// to the start listeners, synchronously, whichever path set the token
  /// (a fresh sign-in, or the stored credential restored at launch).
  static void setAccountKey(String key) {
    final previous = _accountKey;
    final next = key.trim();
    _accountKey = next;
    if (previous != next) _accountEpoch++;
    AccountCacheStore.bindAccount(next);
    if (next.isNotEmpty) unawaited(adoptLegacyRecords(next));

    final anotherAccount = next.isNotEmpty &&
        _lastNonEmptyAccountKey.isNotEmpty &&
        next != _lastNonEmptyAccountKey;
    if (next.isNotEmpty) _lastNonEmptyAccountKey = next;

    // Let shells adopt guest routes before the takeover observer removes
    // routes that still belong to an earlier account.
    if (previous.isEmpty && next.isNotEmpty) _notifySessionStarted();
    if (anotherAccount) _notifyAnotherAccount();
  }

  static void _notifyAnotherAccount() {
    for (final listener in List<VoidCallback>.of(_anotherAccountListeners)) {
      try {
        listener();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('AccountIdentity: another-account listener failed: $e');
        }
      }
    }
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
    if (key.trim().isEmpty || _legacyDiscarded) return Future<void>.value();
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
      _legacyDiscarded = complete;
    } catch (_) {
      // Tried again at the next sign-in.
    }
    _legacyAdoption = null;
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
  static Future<void> notifyChanged({
    AccountCleanupKind kind = AccountCleanupKind.records,
  }) async {
    notifyListenersChanged();
    await runCleanup(kind, purgeChangedAccount);
  }

  /// Runs cleanup in increasing scope under one future. Same-sized or smaller
  /// requests join; each new larger request is appended before that future ends.
  static Future<void> runCleanup(
    AccountCleanupKind kind,
    Future<void> Function() cleanup,
  ) {
    final running = _pendingCleanup;
    if (running != null) {
      assert(
        !identical(Zone.current[_cleanupZoneKey], running),
        'A cleanup callback must call its inner cleanup function.',
      );
      if (kind.index > running.kind.index) {
        running.kind = kind;
        running.append(cleanup, _cleanupZoneKey);
      }
      return running.future;
    }

    final created = _PendingAccountCleanup(kind);
    _pendingCleanup = created;
    created.append(cleanup, _cleanupZoneKey);
    created.finishWhenStable(() {
      if (identical(_pendingCleanup, created)) _pendingCleanup = null;
    });
    return created.future;
  }

  /// Calls [forget] when the account leaves on purpose: a sign-out or a reset
  /// of this device. A session that merely ended keeps what its person was
  /// writing. The listeners of a change are told just before its kind is known,
  /// so this looks again right after them.
  static void whenLeavingOnPurpose(VoidCallback forget) {
    bool onPurpose() =>
        pendingCleanupKind == AccountCleanupKind.signOut ||
        pendingCleanupKind == AccountCleanupKind.reset;
    if (onPurpose()) return forget();
    scheduleMicrotask(() {
      if (onPurpose()) forget();
    });
  }

  static bool get cleanupPending => _pendingCleanup != null;
  static AccountCleanupKind? get pendingCleanupKind => _pendingCleanup?.kind;

  /// Resumes the durable cache-purge marker left by an interrupted process.
  /// Startup calls this before reading or adopting a stored account.
  static Future<void> resumeInterruptedCleanup() async {
    if (_pendingCleanup != null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!AccountCacheStore.hasPendingPurge(prefs)) return;
    await runCleanup(AccountCleanupKind.records, purgeChangedAccount);
  }

  /// A new session waits for the full cleanup before taking the session lock.
  static Future<void> waitForPendingCleanup() async {
    if (!_interruptedCleanupDone) {
      final check = _interruptedCleanupCheck ??= resumeInterruptedCleanup();
      try {
        await check;
        _interruptedCleanupDone = true;
      } catch (_) {
        // Asked again next time: one failed read must not refuse every sign-in
        // until the app is started again.
        if (identical(_interruptedCleanupCheck, check)) {
          _interruptedCleanupCheck = null;
        }
        rethrow;
      }
    }
    final pending = _pendingCleanup;
    if (pending != null) await pending.future;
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

  /// Purges device-level account data inside the one serialized cleanup.
  static Future<void> purgeChangedAccount() => AccountCacheStore.purge(
        extraKeys: _purgedKeys,
        prefixes: _purgedKeyPrefixes,
      );

  /// Clears the account and the two checks made once per start. Tests only.
  /// With [startupDone] both count as done, as they are after the first moments
  /// of a running app.
  @visibleForTesting
  static void resetForTesting({bool startupDone = false}) {
    _accountKey = '';
    _lastNonEmptyAccountKey = '';
    AccountCacheStore.bindAccount('');
    _legacyAdoption = null;
    _legacyDiscarded = startupDone;
    _pendingCleanup = null;
    _interruptedCleanupCheck = null;
    _interruptedCleanupDone = startupDone;
  }
}
