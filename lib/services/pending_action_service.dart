import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/pending_action_intent.dart';

enum PendingActionClaimStatus { acquired, inProgress, abandoned }

class PendingActionExecutionClaim {
  const PendingActionExecutionClaim(this.status, {this.token});

  final PendingActionClaimStatus status;
  final String? token;
}

/// Durable single-slot storage for the action a visitor attempted before they
/// had an account.
///
/// A single slot is intentional: the funnel only ever needs the most recent
/// attempt, and keeping one record means a stale intent can never accumulate.
/// Every read validates the stored value, so a corrupted or
/// tampered preference degrades to "no pending action" instead of driving
/// navigation or a mutation.
///
/// All methods are defensive and never throw — the activation funnel must never
/// break public browsing.
class PendingActionService {
  const PendingActionService();

  static const String storageKey = 'kubus_pending_action_v1';

  /// Marks intents whose action already ran, so a refresh or a second
  /// confirmation tap cannot execute the same mutation twice.
  static const String completedKeyPrefix = 'kubus_pending_action_done_';
  static const String executionClaimKeyPrefix = 'kubus_pending_action_claim_';
  static const Duration executionClaimTimeout = Duration(minutes: 2);

  String _executionClaimKey(PendingActionIntent intent) {
    final owner = Uri.encodeComponent(intent.capturedByUserId?.trim() ?? '');
    return '$executionClaimKeyPrefix$owner.${intent.identityKey}';
  }

  Map<String, dynamic>? _decodeExecutionClaim(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['token'] is! String ||
          decoded['intentCreatedAtUtc'] is! String ||
          decoded['claimedAtUtc'] is! String) {
        return null;
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  Future<PendingActionExecutionClaim> claimExecution({
    required PendingActionIntent intent,
    SharedPreferences? prefs,
    DateTime? nowUtc,
  }) async {
    try {
      final p = await _prefs(prefs);
      final key = _executionClaimKey(intent);
      final now = (nowUtc ?? DateTime.now()).toUtc();
      final intentCreatedAtUtc = intent.createdAtUtc.toUtc().toIso8601String();
      final storedIntent = PendingActionIntent.decode(p.getString(storageKey));
      if (storedIntent == null ||
          storedIntent.identityKey != intent.identityKey ||
          storedIntent.createdAtUtc.toUtc().toIso8601String() !=
              intentCreatedAtUtc ||
          (storedIntent.capturedByUserId ?? '').trim() !=
              (intent.capturedByUserId ?? '').trim() ||
          storedIntent.status != PendingActionStatus.captured) {
        return const PendingActionExecutionClaim(
          PendingActionClaimStatus.inProgress,
        );
      }
      final existing = _decodeExecutionClaim(p.getString(key));
      var recoveryCount = 0;
      if (existing != null) {
        final claimedAt = DateTime.tryParse(existing['claimedAtUtc'] as String);
        if (claimedAt != null) {
          final age = now.difference(claimedAt.toUtc());
          final sameIntent =
              existing['intentCreatedAtUtc'] == intentCreatedAtUtc;
          if (sameIntent) {
            if (age < executionClaimTimeout) {
              return const PendingActionExecutionClaim(
                PendingActionClaimStatus.inProgress,
              );
            }
            final storedRecoveryCount = existing['recovery_count'];
            recoveryCount = storedRecoveryCount == null
                ? 0
                : storedRecoveryCount is int
                    ? storedRecoveryCount
                    : 1;
            if (!intent.actionType.requiresCrossTabClaim ||
                recoveryCount >= 1) {
              return const PendingActionExecutionClaim(
                PendingActionClaimStatus.abandoned,
              );
            }
            // These action types only reopen a page or form. Give one stale
            // execution lease a fresh owner so closing the app mid-navigation
            // does not strand the entry point indefinitely.
            recoveryCount = 1;
          }
        }
      }

      final token =
          '${now.microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff)}';
      final encoded = jsonEncode(<String, Object>{
        'token': token,
        'intentCreatedAtUtc': intentCreatedAtUtc,
        'claimedAtUtc': now.toIso8601String(),
        'recovery_count': recoveryCount,
      });
      if (!await p.setString(key, encoded)) {
        return const PendingActionExecutionClaim(
          PendingActionClaimStatus.inProgress,
        );
      }
      final readBack = _decodeExecutionClaim(p.getString(key));
      if (readBack?['token'] != token ||
          readBack?['intentCreatedAtUtc'] != intentCreatedAtUtc) {
        return const PendingActionExecutionClaim(
          PendingActionClaimStatus.inProgress,
        );
      }
      return PendingActionExecutionClaim(
        PendingActionClaimStatus.acquired,
        token: token,
      );
    } catch (_) {
      return const PendingActionExecutionClaim(
        PendingActionClaimStatus.inProgress,
      );
    }
  }

  Future<SharedPreferences> _prefs(SharedPreferences? prefs) async =>
      prefs ?? await SharedPreferences.getInstance();

  /// Persists [intent], replacing any earlier one. Invalid intents are ignored.
  Future<bool> save(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    if (!intent.isValid) return false;
    try {
      final p = await _prefs(prefs);
      final previous = PendingActionIntent.decode(p.getString(storageKey));
      final sameOwner = (previous?.capturedByUserId ?? '').trim() ==
          (intent.capturedByUserId ?? '').trim();
      if (previous?.identityKey == intent.identityKey &&
          sameOwner &&
          previous?.status == PendingActionStatus.done) {
        return true;
      }
      await p.setString(storageKey, intent.encode());
      await p.remove('$completedKeyPrefix${intent.identityKey}');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Reads the stored intent. A valid action is kept across restarts and
  /// email-verification round trips; malformed values are discarded.
  Future<PendingActionIntent?> read({
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      final intent = PendingActionIntent.decode(p.getString(storageKey));
      if (intent == null) {
        await p.remove(storageKey);
        return null;
      }
      if (!intent.isValid) {
        await clear(prefs: p);
        return null;
      }
      if (intent.isExpiredAt(DateTime.now().toUtc())) {
        await clear(prefs: p);
        return null;
      }
      return intent;
    } catch (_) {
      return null;
    }
  }

  /// True when the intent was already executed and must not run again.
  Future<bool> isCompleted(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      return p.getBool('$completedKeyPrefix${intent.identityKey}') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Records that [intent] ran, keeping the visible done receipt in storage.
  Future<void> markCompleted(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      await p.setBool('$completedKeyPrefix${intent.identityKey}', true);
      await _updateStatus(
        p,
        intent,
        PendingActionStatus.done,
        failureStage: null,
      );
    } catch (_) {
      // Best effort: the in-memory guard in PendingActionProvider still holds.
    }
  }

  /// Records that a comment's composer was restored while retaining its draft
  /// until the visitor sends it or replaces the kept action.
  Future<void> markEntryRestored(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      await _updateStatus(
        await _prefs(prefs),
        intent,
        PendingActionStatus.entryRestored,
        failureStage: null,
      );
    } catch (_) {
      // The in-memory continuation still lets the current composer restore.
    }
  }

  Future<void> markWaitingForEmail(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      await _updateStatus(
        await _prefs(prefs),
        intent,
        PendingActionStatus.waitingForEmail,
        failureStage: null,
      );
    } catch (_) {
      // The action remains in memory if a preference write fails.
    }
  }

  Future<void> markFailed(
    PendingActionIntent intent, {
    required String failureStage,
    SharedPreferences? prefs,
  }) async {
    try {
      await _updateStatus(
        await _prefs(prefs),
        intent,
        PendingActionStatus.failed,
        failureStage: failureStage,
      );
    } catch (_) {
      // No raw exception is ever stored as user-facing copy.
    }
  }

  Future<void> markCaptured(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      await _updateStatus(
        await _prefs(prefs),
        intent,
        PendingActionStatus.captured,
        failureStage: null,
      );
    } catch (_) {
      // The action remains in memory if a preference write fails.
    }
  }

  Future<void> _updateStatus(
    SharedPreferences prefs,
    PendingActionIntent intent,
    PendingActionStatus status, {
    required String? failureStage,
  }) async {
    final stored = PendingActionIntent.decode(prefs.getString(storageKey));
    if (stored == null ||
        stored.identityKey != intent.identityKey ||
        (stored.capturedByUserId ?? '').trim() !=
            (intent.capturedByUserId ?? '').trim()) {
      return;
    }
    final updated = stored.copyWith(
      status: status,
      failureStage: failureStage,
      clearFailureStage: failureStage == null,
    );
    await prefs.setString(storageKey, updated.encode());
  }

  Future<void> clear({SharedPreferences? prefs}) async {
    try {
      final p = await _prefs(prefs);
      await p.remove(storageKey);
    } catch (_) {
      // Ignored.
    }
  }

  /// Clears [intent] only while the single slot still names its exact capture
  /// and owner. Returns false only when storage refused the operation.
  Future<bool> clearIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      final stored = PendingActionIntent.decode(p.getString(storageKey));
      if (!_matchesCapture(stored, intent)) return true;
      return await p.remove(storageKey);
    } catch (_) {
      return false;
    }
  }

  /// Updates a restored comment only while storage still names its exact
  /// capture and owner. A stale page cannot overwrite another action.
  Future<bool> updateCommentDraftIfMatches(
    PendingActionIntent intent, {
    required String draftText,
    required String? replyToCommentId,
    required String? replyToAuthorName,
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      final stored = PendingActionIntent.decode(p.getString(storageKey));
      if (!_matchesCapture(stored, intent) ||
          stored?.actionType != PendingActionType.comment ||
          stored?.status == PendingActionStatus.done ||
          stored?.status == PendingActionStatus.failed) {
        return false;
      }
      final updated = stored!.copyWith(
        draftText: draftText,
        replyToCommentId: replyToCommentId,
        replyToAuthorName: replyToAuthorName,
        replaceReplyTarget: true,
      );
      return await p.setString(storageKey, updated.encode());
    } catch (_) {
      return false;
    }
  }

  /// Replaces a refused action with a terminal receipt if its removal failed.
  Future<bool> markDeclinedIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) =>
      _markTerminalIfMatches(
        intent,
        PendingActionStatus.failed,
        failureStage: 'declined',
        prefs: prefs,
      );

  /// Makes a confirmed restored comment terminal if removing it failed.
  Future<bool> markCommentDraftCompletedIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) =>
      _markTerminalIfMatches(
        intent,
        PendingActionStatus.done,
        failureStage: null,
        prefs: prefs,
      );

  Future<bool> _markTerminalIfMatches(
    PendingActionIntent intent,
    PendingActionStatus status, {
    required String? failureStage,
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      final stored = PendingActionIntent.decode(p.getString(storageKey));
      if (!_matchesCapture(stored, intent)) return true;
      final updated = stored!.copyWith(
        status: status,
        failureStage: failureStage,
        clearFailureStage: failureStage == null,
        clearCommentDraft: true,
      );
      return await p.setString(storageKey, updated.encode());
    } catch (_) {
      return false;
    }
  }

  bool _matchesCapture(
      PendingActionIntent? stored, PendingActionIntent intent) {
    return stored != null &&
        stored.identityKey == intent.identityKey &&
        stored.createdAtUtc.toUtc() == intent.createdAtUtc.toUtc() &&
        (stored.capturedByUserId ?? '').trim() ==
            (intent.capturedByUserId ?? '').trim();
  }

  /// Takes a completed form-entry receipt only while the stored slot still
  /// names that exact owner, target and capture. A page can then open its form
  /// once without consuming a newer action captured in another tab.
  Future<bool> takeOpenEntry(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    if (!intent.actionType.opensFormAfterConfirmation ||
        intent.status != PendingActionStatus.done) {
      return false;
    }
    try {
      final p = await _prefs(prefs);
      final stored = PendingActionIntent.decode(p.getString(storageKey));
      if (stored != null && stored.isExpiredAt(DateTime.now().toUtc())) {
        await p.remove(storageKey);
        await p.remove('$completedKeyPrefix${stored.identityKey}');
        return false;
      }
      if (stored == null ||
          stored.identityKey != intent.identityKey ||
          stored.createdAtUtc.toUtc() != intent.createdAtUtc.toUtc() ||
          (stored.capturedByUserId ?? '').trim() !=
              (intent.capturedByUserId ?? '').trim() ||
          stored.status != PendingActionStatus.done) {
        return false;
      }
      await p.remove(storageKey);
      await p.remove('$completedKeyPrefix${intent.identityKey}');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Drops the exactly-once marker so the same target can be actioned again in
  /// a later, deliberately re-captured intent.
  Future<void> clearCompletedMarker(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    try {
      final p = await _prefs(prefs);
      await p.remove('$completedKeyPrefix${intent.identityKey}');
    } catch (_) {
      // Ignored.
    }
  }

  /// Removes every exactly-once marker.
  ///
  /// Used on sign-out: the markers describe what the departing account already
  /// did, and they would otherwise accumulate without bound.
  Future<void> clearCompletionMarkers({SharedPreferences? prefs}) async {
    try {
      final p = await _prefs(prefs);
      final keys = p
          .getKeys()
          .where((key) => key.startsWith(completedKeyPrefix))
          .toList(growable: false);
      for (final key in keys) {
        await p.remove(key);
      }
    } catch (_) {
      // Ignored.
    }
  }
}
