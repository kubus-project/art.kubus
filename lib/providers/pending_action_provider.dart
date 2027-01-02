import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/pending_action_intent.dart';
import '../providers/artwork_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/saved_items_provider.dart';
import '../services/backend_api_service.dart';
import '../services/pending_action_executor.dart';
import '../services/pending_action_service.dart';
import '../services/telemetry/telemetry_config.dart';
import '../services/telemetry/telemetry_service.dart';

/// Owns the "what were you trying to do?" continuation across authentication.
///
/// The flow is deliberately explicit at every step:
///
/// 1. A guest attempts an identity-dependent action -> [capture].
/// 2. They authenticate; the app returns to the captured route.
/// 3. [restore] surfaces the intent as *awaiting confirmation* — it is never
///    replayed automatically.
/// 4. [confirm] drives the mutation to its requested state and records a
///    durable receipt so later starts cannot repeat it.
/// 5. Leaving the introduction withdraws this in-memory offer but keeps the
///    durable intent and its target context.
///
/// Malformed storage and unsafe routes are handled in
/// [PendingActionService] / [PendingActionIntent], so this provider only ever
/// sees an intent that is safe to act on.
class PendingActionProvider extends ChangeNotifier {
  PendingActionProvider({
    PendingActionService service = const PendingActionService(),
    PendingActionExecutor executor = const PendingActionExecutor(),
    TelemetryService? telemetry,
  })  : _service = service,
        _executor = executor,
        _telemetry = telemetry ?? TelemetryService();

  final PendingActionService _service;
  final PendingActionExecutor _executor;
  final TelemetryService _telemetry;

  // The owner of "who is signed in". An intent is pinned to, and claimed by,
  // the account it names; nothing here reads the device's stored user id.
  ProfileProvider? _identityOwner;

  /// Hands in the owner. Called by the provider tree on every owner change.
  void bindIdentityOwner(ProfileProvider owner) {
    if (_disposed) return;
    _identityOwner = owner;
  }

  PendingActionIntent? _pending;
  bool _awaitingConfirmation = false;

  // The control a visitor was on when they continued into sign-in. The screen
  // it lives on is replaced by that journey, so the rebuilt control claims
  // keyboard focus once, instead of focus falling back to the page's start.
  String? _focusReturnKey;
  bool _executing = false;
  PendingActionIntent? _settled;
  PendingActionIntent? _lastSettled;
  PendingActionExecutionResult? _lastSettledResult;
  int _settledRevision = 0;
  bool _disposed = false;
  int _lifecycleEpoch = 0;

  /// In-memory exactly-once guard. Complements the persisted marker so a
  /// double tap within one session cannot start two mutations.
  final Set<String> _executedKeys = <String>{};
  final Set<String> _declinedKeys = <String>{};
  final Set<String> _restoredCommentDraftKeys = <String>{};
  // When persistence cannot pin a newly claimed intent, keep the owner for
  // this process and remove the unowned stored copy. The original owner may
  // still complete the in-memory intent once during this session.
  static final Map<String, String> _sessionOnlyClaimOwners = <String, String>{};

  PendingActionIntent? get pending => _pending;

  /// State and target snapshot the introduction pages can render after a
  /// restart, email link or return from a protected action.
  PendingActionStatus get status =>
      _pending?.status ?? PendingActionStatus.none;

  String? get failureMessageId => _pending?.failureMessageId;

  /// True when an intent was restored after authentication and the visitor has
  /// not yet confirmed or cancelled it.
  bool get isAwaitingConfirmation => _awaitingConfirmation && _pending != null;

  bool get isExecuting => _executing;

  /// The most recently confirmed intent that succeeded (or that only restored
  /// an entry point, such as a comment composer), until a screen takes it.
  ///
  /// Lets the screen the visitor was returned to react to the outcome, for
  /// example by refreshing a like or focusing its composer, without the screen
  /// having to know about the continuation host.
  PendingActionIntent? takeSettled() {
    if (_disposed) return null;
    final settled = _settled;
    _settled = null;
    return settled;
  }

  /// Increases each time an intent succeeds. A screen that needs every outcome,
  /// not just the first to take it, compares this with the revision it last
  /// handled and then reads [lastSettled] and [lastSettledResult].
  int get settledRevision => _settledRevision;

  @override
  void dispose() {
    _disposed = true;
    _lifecycleEpoch++;
    super.dispose();
  }

  /// The most recent successful intent, kept after [takeSettled] runs.
  PendingActionIntent? get lastSettled => _lastSettled;

  /// The outcome of [lastSettled], including any confirmed post like state.
  PendingActionExecutionResult? get lastSettledResult => _lastSettledResult;

  /// Persists the action a guest just attempted.
  Future<void> capture(PendingActionIntent intent) async {
    if (_disposed || _declinedKeys.contains(_captureKey(intent))) return;
    final lifecycleEpoch = _lifecycleEpoch;
    if (!intent.isValid) return;
    final stamped = intent.copyWith(
      sessionId: intent.sessionId ?? _telemetry.currentSessionId,
      // Pin an intent captured while signed in to that account, so a later
      // sign-out and sign-in on the same device cannot inherit it.
      capturedByUserId: intent.capturedByUserId ?? _currentUserId(),
    );
    final saved = await _service.save(stamped);
    if (!saved || _disposed || lifecycleEpoch != _lifecycleEpoch) return;
    final stored = await _service.read();
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return;
    final effective = stored?.identityKey == stamped.identityKey &&
            stored?.status == PendingActionStatus.done &&
            (stored?.capturedByUserId ?? '').trim() ==
                (stamped.capturedByUserId ?? '').trim()
        ? stored!
        : stamped;
    final previous = _pending;
    if (previous != null) {
      _sessionOnlyClaimOwners.remove(previous.identityKey);
    }
    _pending = effective;
    _awaitingConfirmation = false;
    _sessionOnlyClaimOwners.remove(effective.identityKey);
    if (effective.status != PendingActionStatus.done) {
      _executedKeys.remove(effective.identityKey);
    }
    notifyListeners();
  }

  /// Records the account-creation boundary while email verification is still
  /// required. The intent and target snapshot stay available to the page.
  Future<void> waitForEmailConfirmation() async {
    final intent = _pending;
    if (_disposed || intent == null) return;
    await _service.markWaitingForEmail(intent);
    if (_disposed || _pending?.identityKey != intent.identityKey) return;
    _pending = intent.copyWith(
      status: PendingActionStatus.waitingForEmail,
      clearFailureStage: true,
    );
    _awaitingConfirmation = false;
    notifyListeners();
  }

  /// Releases the email wait so the authenticated coordinator can execute the
  /// action once the account is allowed to perform it.
  Future<void> emailConfirmationArrived() async {
    final intent = _pending;
    if (_disposed || intent == null) return;
    await _service.markCaptured(intent);
    if (_disposed || _pending?.identityKey != intent.identityKey) return;
    _pending = intent.copyWith(
      status: PendingActionStatus.captured,
      clearFailureStage: true,
    );
    _awaitingConfirmation = false;
    notifyListeners();
  }

  /// Loads a stored intent after authentication and marks it for confirmation.
  ///
  /// Returns the intent when one is ready to be confirmed, otherwise null.
  Future<PendingActionIntent?> restore() async {
    if (_disposed) return null;
    final lifecycleEpoch = _lifecycleEpoch;
    final intent = await _service.read();
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return null;
    if (intent == null) {
      final pending = _pending;
      final sessionOnlyOwner =
          pending == null ? null : _sessionOnlyClaimOwners[pending.identityKey];
      if (pending != null && sessionOnlyOwner != null) {
        if (_currentUserId() == sessionOnlyOwner) {
          _awaitingConfirmation =
              pending.status == PendingActionStatus.captured;
          notifyListeners();
          return pending;
        }
        _awaitingConfirmation = false;
        return null;
      }
      if (_pending != null || _awaitingConfirmation) {
        _pending = null;
        _awaitingConfirmation = false;
        notifyListeners();
      }
      return null;
    }

    if (_declinedKeys.contains(_captureKey(intent)) ||
        (intent.status == PendingActionStatus.failed &&
            intent.failureStage == 'declined')) {
      if (_pending?.identityKey == intent.identityKey) _withdraw();
      return null;
    }

    final sessionOnlyOwner = _sessionOnlyClaimOwners[intent.identityKey];
    if (sessionOnlyOwner != null &&
        sessionOnlyOwner != _currentUserId()?.trim()) {
      _withdraw();
      return null;
    }

    // An intent captured by a different account must never be offered to this
    // one — that would let one person's pending action run under another's
    // identity on a shared device.
    final owner = _identityOwner;
    final capturedBy = (intent.capturedByUserId ?? '').trim();
    if (!(owner?.isSignedIn ?? false) &&
        (owner != null || capturedBy.isNotEmpty)) {
      // Nobody is signed in to claim it yet (a profile that has not loaded, or
      // will not load, names no one), so it stays where it is, unsaid.
      return null;
    }
    if (!intent.isClaimableBy(_currentUserId())) {
      // Another account's: not offered, and left where its owner finds it.
      _withdraw();
      return null;
    }

    // Offered to a signed-in account, a guest's intent becomes that account's.
    final claimed = await _claim(intent, _currentUserId());
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return null;
    if (claimed == null) {
      _withdraw();
      return null;
    }

    final completed = await _service.isCompleted(claimed);
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return null;
    final terminal = completed ||
        _executedKeys.contains(claimed.identityKey) ||
        claimed.status == PendingActionStatus.entryRestored ||
        claimed.status == PendingActionStatus.done ||
        claimed.status == PendingActionStatus.failed;
    if (completed && claimed.status != PendingActionStatus.done) {
      await _service.markCompleted(claimed);
    }

    _pending = completed && claimed.status != PendingActionStatus.done
        ? claimed.copyWith(status: PendingActionStatus.done)
        : claimed;
    _awaitingConfirmation =
        !terminal && claimed.status == PendingActionStatus.captured;
    notifyListeners();

    if (terminal || claimed.status == PendingActionStatus.waitingForEmail) {
      return _pending;
    }

    unawaited(_telemetry.trackPendingActionRestored(
      actionType: claimed.actionType.storageValue,
      targetType: claimed.targetType.storageValue,
      sourceScreen: claimed.sourceScreen,
    ));
    return _pending;
  }

  /// Keeps the stored intent for [accountId] when the run it belonged to was
  /// overtaken by another sign-in.
  Future<void> reserveFor(String accountId) async {
    // With nobody to say who is signed in, a claim could never be checked
    // and the action would be offered to no one.
    if (_disposed || _identityOwner == null) return;
    final intent = await _service.read();
    if (_disposed) return;
    final claimed = intent == null ? null : await _claim(intent, accountId);
    if (_disposed) return;
    _withdraw();
    // A claim that could not be stored lives on here, for its owner only.
    if (claimed != null &&
        _sessionOnlyClaimOwners.containsKey(claimed.identityKey)) {
      _pending = claimed;
      notifyListeners();
    }
  }

  /// False when the pending action is another account's than the one now
  /// signed in, or an account's and nobody is.
  bool get isForSignedInAccount =>
      _pending?.isClaimableBy(_currentUserId()) ?? false;

  Future<PendingActionIntent?> _claim(
    PendingActionIntent intent,
    String? accountId,
  ) async {
    final owner = (accountId ?? '').trim();

    // restore() may have read this record before another tab claimed or
    // completed it. Always decide from the durable copy immediately before
    // writing an owner, and refuse a replacement action with the same stable
    // identity but a different capture timestamp.
    final stored = await _service.read();
    if (_disposed ||
        stored == null ||
        stored.identityKey != intent.identityKey ||
        stored.createdAtUtc.toUtc() != intent.createdAtUtc.toUtc()) {
      return null;
    }
    final storedOwner = (stored.capturedByUserId ?? '').trim();
    // A finished action is a receipt: its owner may still read it after a
    // reload, and nobody else takes it over.
    if (stored.status == PendingActionStatus.done) {
      return storedOwner == owner ? stored : null;
    }
    if (owner.isEmpty) return storedOwner.isEmpty ? stored : null;
    if (storedOwner.isNotEmpty) {
      return storedOwner == owner ? stored : null;
    }

    final claimed = stored.copyWith(capturedByUserId: owner);
    final saved = await _service.save(claimed);
    if (saved) {
      final readBack = await _service.read();
      if (_disposed ||
          readBack == null ||
          readBack.identityKey != intent.identityKey ||
          readBack.createdAtUtc.toUtc() != intent.createdAtUtc.toUtc() ||
          readBack.status == PendingActionStatus.done ||
          (readBack.capturedByUserId ?? '').trim() != owner) {
        return null;
      }
      _sessionOnlyClaimOwners.remove(intent.identityKey);
      return readBack;
    } else {
      _sessionOnlyClaimOwners[intent.identityKey] = owner;
      // Best effort: an unowned copy must not be claimable by another account.
      await _service.clearIfMatches(stored);
    }
    return claimed;
  }

  /// Stops offering without touching what is stored.
  void _withdraw() {
    if (_disposed || (_pending == null && !_awaitingConfirmation)) return;
    _pending = null;
    _awaitingConfirmation = false;
    notifyListeners();
  }

  /// Records that the confirmation surface was shown to the visitor.
  void markConfirmationViewed() {
    if (_disposed) return;
    final intent = _pending;
    if (intent == null) return;
    unawaited(_telemetry.trackPendingActionConfirmationViewed(
      actionType: intent.actionType.storageValue,
      targetType: intent.targetType.storageValue,
    ));
  }

  /// Runs the confirmed action exactly once and clears the intent on success.
  Future<PendingActionExecutionResult> confirm({
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
  }) async {
    if (_disposed) {
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    final lifecycleEpoch = _lifecycleEpoch;
    final intent = _pending;
    if (intent == null) {
      return const PendingActionExecutionResult(PendingActionOutcome.failed);
    }
    if (_declinedKeys.contains(_captureKey(intent))) {
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    if (intent.status == PendingActionStatus.done) {
      return const PendingActionExecutionResult(PendingActionOutcome.completed);
    }
    if (intent.status == PendingActionStatus.failed ||
        intent.status == PendingActionStatus.waitingForEmail) {
      return const PendingActionExecutionResult(PendingActionOutcome.failed);
    }
    if (_executing) {
      return const PendingActionExecutionResult(PendingActionOutcome.failed);
    }
    if (!isForSignedInAccount) {
      _withdraw();
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    final ownerAtStart = _currentUserId();
    final backendApi = BackendApiService();
    final sessionAtStart = backendApi.pendingAuthAccountKey;
    final epochAtStart = backendApi.authSessionEpoch;
    // A credential refresh for this same account keeps the confirmed action.
    // When the credential has no account claim, only its epoch can identify it.
    bool sessionEnded() {
      if (sessionAtStart.isNotEmpty) {
        return !backendApi.isSessionOfAccount(sessionAtStart);
      }
      return backendApi.authSessionEpoch != epochAtStart;
    }

    bool isStillCurrent() =>
        !_disposed &&
        lifecycleEpoch == _lifecycleEpoch &&
        !_declinedKeys.contains(_captureKey(intent)) &&
        _currentUserId() == ownerAtStart &&
        !sessionEnded() &&
        _pending?.identityKey == intent.identityKey;
    final alreadyCompleted = await _service.isCompleted(intent);
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    final currentIntent = _pending;
    if (_declinedKeys.contains(_captureKey(intent)) ||
        _currentUserId() != ownerAtStart ||
        sessionEnded() ||
        currentIntent == null ||
        currentIntent.identityKey != intent.identityKey ||
        !intent.isClaimableBy(ownerAtStart)) {
      _withdraw();
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    if (_executedKeys.contains(intent.identityKey) || alreadyCompleted) {
      if (!alreadyCompleted) await _service.markCompleted(intent);
      if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      if (_declinedKeys.contains(_captureKey(intent)) ||
          _currentUserId() != ownerAtStart ||
          sessionEnded() ||
          _pending?.identityKey != intent.identityKey) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      _pending = intent.copyWith(status: PendingActionStatus.done);
      _awaitingConfirmation = false;
      notifyListeners();
      return const PendingActionExecutionResult(PendingActionOutcome.completed);
    }

    PendingActionExecutionResult? result;
    String? failureStageOverride;
    if (intent.actionType.requiresCrossTabClaim) {
      final claim = await _service.claimExecution(intent: intent);
      if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      if (_declinedKeys.contains(_captureKey(intent)) ||
          _currentUserId() != ownerAtStart ||
          sessionEnded() ||
          _pending?.identityKey != intent.identityKey) {
        _withdraw();
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      if (claim.status == PendingActionClaimStatus.inProgress) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      if (claim.status == PendingActionClaimStatus.abandoned) {
        result = const PendingActionExecutionResult(
          PendingActionOutcome.failed,
        );
        failureStageOverride = 'execution_claim_abandoned';
      }
    }

    if (result == null) {
      _executing = true;
      _executedKeys.add(intent.identityKey);
      notifyListeners();
      if (_disposed ||
          lifecycleEpoch != _lifecycleEpoch ||
          _declinedKeys.contains(_captureKey(intent)) ||
          _currentUserId() != ownerAtStart ||
          sessionEnded() ||
          _pending?.identityKey != intent.identityKey) {
        _executing = false;
        _executedKeys.remove(intent.identityKey);
        _withdraw();
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }

      try {
        result = await _executor.execute(
          intent: intent,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
          isStillCurrent: isStillCurrent,
        );
      } finally {
        if (!_disposed && lifecycleEpoch == _lifecycleEpoch) {
          _executing = false;
        }
      }
    }

    if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }

    if (_declinedKeys.contains(_captureKey(intent)) ||
        _currentUserId() != ownerAtStart ||
        sessionEnded() ||
        _pending?.identityKey != intent.identityKey) {
      // A successful request still belongs to the old account. Keep its
      // in-memory execution guard so returning to that account cannot run it
      // twice; an unsuccessful attempt can be retried by its owner.
      if (!result.didSucceed) {
        _executedKeys.remove(intent.identityKey);
      }
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }

    final executionResult = result;
    if (executionResult.outcome == PendingActionOutcome.cancelled) {
      _executedKeys.remove(intent.identityKey);
      if (!_disposed) notifyListeners();
      return executionResult;
    }

    if (executionResult.didSucceed) {
      if (executionResult.outcome == PendingActionOutcome.entryRestored &&
          intent.actionType == PendingActionType.comment) {
        await _service.markEntryRestored(intent);
        if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
          return const PendingActionExecutionResult(
            PendingActionOutcome.cancelled,
          );
        }
        if (_currentUserId() != ownerAtStart ||
            sessionEnded() ||
            _pending?.identityKey != intent.identityKey) {
          return const PendingActionExecutionResult(
            PendingActionOutcome.cancelled,
          );
        }
        _settled = intent;
        _lastSettled = intent;
        _lastSettledResult = executionResult;
        _settledRevision += 1;
        _pending = intent.copyWith(
          status: PendingActionStatus.entryRestored,
          clearFailureStage: true,
        );
        _awaitingConfirmation = false;
        notifyListeners();
        return executionResult;
      }
      await _service.markCompleted(intent);
      if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      if (_currentUserId() != ownerAtStart ||
          sessionEnded() ||
          _pending?.identityKey != intent.identityKey) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      _settled = intent;
      _lastSettled = intent;
      _lastSettledResult = executionResult;
      _settledRevision += 1;
      unawaited(_telemetry.trackPendingActionCompleted(
        actionType: intent.actionType.storageValue,
        targetType: intent.targetType.storageValue,
      ));
      final milestone = _milestoneFor(intent.actionType);
      if (milestone != null) {
        unawaited(_telemetry.trackFirstEngagement(
          milestone: milestone,
          targetType: intent.targetType.storageValue,
        ));
      }
      _pending = intent.copyWith(
        status: PendingActionStatus.done,
        clearFailureStage: true,
      );
      _awaitingConfirmation = false;
      notifyListeners();
      return executionResult;
    }

    // Keep the failed receipt and its action-specific copy key. A deliberate
    // new press at the target creates a fresh captured intent.
    final failureStage = failureStageOverride ?? executionResult.failureStage;
    await _service.markFailed(intent, failureStage: failureStage);
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
      return const PendingActionExecutionResult(
        PendingActionOutcome.cancelled,
      );
    }
    if (_currentUserId() != ownerAtStart ||
        sessionEnded() ||
        _pending?.identityKey != intent.identityKey) {
      _executedKeys.remove(intent.identityKey);
      return const PendingActionExecutionResult(
        PendingActionOutcome.cancelled,
      );
    }
    unawaited(_telemetry.trackPendingActionFailed(
      actionType: intent.actionType.storageValue,
      targetType: intent.targetType.storageValue,
      failureStage: failureStage,
    ));
    _pending = intent.copyWith(
      status: PendingActionStatus.failed,
      failureStage: failureStage,
    );
    _awaitingConfirmation = false;
    notifyListeners();
    return executionResult;
  }

  /// Takes the kept comment draft for its exact target once per provider
  /// lifetime. The stored action remains until a successful send clears it, so
  /// a browser restart can restore the same words and reply target.
  PendingActionIntent? takeRestoredCommentDraft({
    required PendingActionTargetType targetType,
    required String targetId,
  }) {
    final intent = _pending;
    if (_disposed ||
        intent == null ||
        intent.actionType != PendingActionType.comment ||
        intent.status != PendingActionStatus.entryRestored ||
        intent.targetType != targetType ||
        intent.targetId != targetId ||
        !intent.isClaimableBy(_currentUserId()) ||
        !_restoredCommentDraftKeys.add(intent.identityKey)) {
      return null;
    }
    return intent;
  }

  /// Removes the exact comment continuation after its composer sends.
  Future<void> completeRestoredCommentDraft(PendingActionIntent intent) async {
    if (_disposed || intent.actionType != PendingActionType.comment) {
      return;
    }
    final removed = await _service.clearIfMatches(intent);
    if (!removed) {
      await _service.markCommentDraftCompletedIfMatches(intent);
    }
    if (_disposed ||
        !intent.isClaimableBy(_currentUserId()) ||
        !_sameCapture(_pending, intent)) {
      return;
    }
    _pending = null;
    _awaitingConfirmation = false;
    _settled = null;
    _lastSettled = null;
    _lastSettledResult = null;
    _restoredCommentDraftKeys.remove(intent.identityKey);
    notifyListeners();
  }

  /// A page with a restored comment closes without sending it. Words that were
  /// deleted end the kept action; words still there wait for the next visit.
  Future<void> leaveRestoredCommentDraft(
    PendingActionIntent intent,
    String text, {
    required String? replyToCommentId,
    required String? replyToAuthorName,
  }) async {
    // Pages call this from dispose, while the tree is locked: answer after it.
    await null;
    final pending = _pending;
    if (_disposed ||
        !intent.isClaimableBy(_currentUserId()) ||
        !_sameCapture(pending, intent)) {
      return;
    }
    if (text.trim().isEmpty) {
      return completeRestoredCommentDraft(intent);
    }
    _pending = pending!.copyWith(
      draftText: text,
      replyToCommentId: replyToCommentId,
      replyToAuthorName: replyToAuthorName,
      replaceReplyTarget: true,
    );
    _restoredCommentDraftKeys.remove(intent.identityKey);
    notifyListeners();
    await _service.updateCommentDraftIfMatches(
      intent,
      draftText: text,
      replyToCommentId: replyToCommentId,
      replyToAuthorName: replyToAuthorName,
    );
  }

  /// One press. "Not now" ends that press, never a later one on the same thing.
  static String _captureKey(PendingActionIntent intent) =>
      '${intent.identityKey}@${intent.createdAtUtc.toUtc().toIso8601String()}';

  bool _sameCapture(
      PendingActionIntent? candidate, PendingActionIntent intent) {
    return candidate != null &&
        candidate.identityKey == intent.identityKey &&
        candidate.createdAtUtc.toUtc() == intent.createdAtUtc.toUtc() &&
        (candidate.capturedByUserId ?? '').trim() ==
            (intent.capturedByUserId ?? '').trim();
  }

  /// Restores and, when permitted, runs the action after authentication.
  /// Email-link continuation and the introduction share this path so the
  /// provider's durable completion receipt prevents a second execution.
  Future<PendingActionIntent?> resumeAfterAuthentication({
    required bool emailConfirmed,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
  }) async {
    if (_disposed) return null;
    // The stored copy decides who may run it: another tab can have kept the
    // action for a different account since this page read it.
    final restored = await restore();
    var intent = emailConfirmed ? restored : restored ?? _pending;
    if (intent == null) return null;

    if (!emailConfirmed) {
      if (intent.status != PendingActionStatus.done &&
          intent.status != PendingActionStatus.failed) {
        await waitForEmailConfirmation();
      }
      return _pending;
    }

    if (intent.status == PendingActionStatus.waitingForEmail) {
      await emailConfirmationArrived();
      intent = _pending;
    }
    if (intent?.status != PendingActionStatus.captured ||
        !isForSignedInAccount ||
        _disposed) {
      return _pending;
    }

    await savedItemsProvider.initialize(syncBackend: true);
    if (_disposed ||
        !isForSignedInAccount ||
        _pending?.identityKey != intent?.identityKey) {
      return _pending;
    }
    await confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    return _pending;
  }

  /// Takes one completed form entry for its owning account and exact target.
  /// Matching both memory and storage means a stale page cannot consume a
  /// replacement action or open the form for another account.
  Future<PendingActionIntent?> takeOpenEntry({
    required PendingActionType actionType,
    required PendingActionTargetType targetType,
    required String targetId,
    PendingActionIntent? expectedIntent,
  }) async {
    if (_disposed || !actionType.opensFormAfterConfirmation) return null;
    await restore();
    final intent = _pending;
    final currentOwner = (_currentUserId() ?? '').trim();
    final storedOwner = (intent?.capturedByUserId ?? '').trim();
    if (intent == null ||
        (expectedIntent != null &&
            (intent.identityKey != expectedIntent.identityKey ||
                intent.createdAtUtc.toUtc() !=
                    expectedIntent.createdAtUtc.toUtc() ||
                (intent.capturedByUserId ?? '').trim() !=
                    (expectedIntent.capturedByUserId ?? '').trim())) ||
        intent.actionType != actionType ||
        intent.targetType != targetType ||
        intent.targetId != targetId ||
        intent.status != PendingActionStatus.done ||
        currentOwner.isEmpty ||
        storedOwner != currentOwner ||
        !isForSignedInAccount) {
      return null;
    }

    final taken = await _service.takeOpenEntry(intent);
    if (!taken ||
        _disposed ||
        _currentUserId()?.trim() != currentOwner ||
        _pending?.identityKey != intent.identityKey ||
        _pending?.createdAtUtc.toUtc() != intent.createdAtUtc.toUtc()) {
      return null;
    }

    _pending = null;
    _awaitingConfirmation = false;
    if (_settled?.identityKey == intent.identityKey) _settled = null;
    if (_lastSettled?.identityKey == intent.identityKey) {
      _lastSettled = null;
      _lastSettledResult = null;
    }
    _executedKeys.remove(intent.identityKey);
    notifyListeners();
    return intent;
  }

  /// Forgets one completed form entry when its map route or owning account is
  /// left before the wallet signature succeeds. The exact capture guard keeps
  /// a newer pending action in storage intact.
  Future<void> discardOpenEntry(PendingActionIntent intent) async {
    if (_disposed || !intent.actionType.opensFormAfterConfirmation) return;
    final removed = await _service.takeOpenEntry(intent);
    if (!removed || _disposed || _pending?.identityKey != intent.identityKey) {
      return;
    }
    _pending = null;
    _awaitingConfirmation = false;
    if (_settled?.identityKey == intent.identityKey) _settled = null;
    if (_lastSettled?.identityKey == intent.identityKey) {
      _lastSettled = null;
      _lastSettledResult = null;
    }
    _executedKeys.remove(intent.identityKey);
    notifyListeners();
  }

  /// Remembers the control to refocus when the account journey it opened is
  /// finished, for a screen that the journey replaces. See [takeFocusReturn].
  void rememberFocusReturn(String key) {
    if (_disposed) return;
    _focusReturnKey = key;
  }

  /// Claims the remembered focus target if it is [key]: true once, so a
  /// control that is rebuilt after the journey takes focus exactly once.
  bool takeFocusReturn(String key) {
    if (_disposed) return false;
    if (_focusReturnKey != key) return false;
    _focusReturnKey = null;
    return true;
  }

  /// The person said "Not now": what they pressed ends here, on this device
  /// too. A kept action runs without asking once an account exists, so one that
  /// was declined must not be left for a later, unrelated sign-in.
  ///
  /// The page answers at once; the returned future ends when this device has
  /// forgotten the press as well.
  Future<void> decline() async {
    if (_disposed) return;
    final intent = _pending;
    final ends = intent != null && intent.status != PendingActionStatus.done;
    if (ends) _declinedKeys.add(_captureKey(intent));
    _pending = null;
    _awaitingConfirmation = false;
    notifyListeners();
    if (ends) await _persistDeclined(intent);
  }

  Future<void> _persistDeclined(PendingActionIntent intent) async {
    final removed = await _service.clearIfMatches(intent);
    if (removed) return;
    // When storage refuses this too, there is nowhere left to write it: this
    // run still blocks the press, and holding the person would not help.
    await _service.markDeclinedIfMatches(intent);
  }

  /// Withdraws this provider's in-memory offer without deleting the durable
  /// action. Its owner can restore it after sign-in or a later app start.
  Future<void> clear() async {
    if (_disposed) return;
    if (_pending == null && !_awaitingConfirmation) return;
    final intent = _pending;
    if (intent != null && intent.status == PendingActionStatus.captured) {
      await _service.markCaptured(intent);
    }
    if (_disposed) return;
    _pending = null;
    _awaitingConfirmation = false;
    notifyListeners();
  }

  /// The signed-in account, or null for a guest.
  String? _currentUserId() {
    return _identityOwner?.currentUser?.accountId;
  }

  PendingActionMilestone? _milestoneFor(PendingActionType type) =>
      switch (type) {
        PendingActionType.save => PendingActionMilestone.save,
        PendingActionType.follow => PendingActionMilestone.follow,
        PendingActionType.contribute => PendingActionMilestone.contribution,
        PendingActionType.like => null,
        PendingActionType.comment => null,
        PendingActionType.claimInstitution ||
        PendingActionType.claimMarker ||
        PendingActionType.addMarker ||
        PendingActionType.supportContact ||
        PendingActionType.supportBug ||
        PendingActionType.supportReply =>
          null,
      };
}
