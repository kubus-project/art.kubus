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
/// 4. The visitor confirms -> [confirm] runs the mutation exactly once.
/// 5. Cancelling ([cancel]) drops the intent and leaves browsing untouched.
///
/// Expiry, malformed storage and unsafe routes are handled in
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
  // When persistence cannot pin a newly claimed intent, keep the owner for
  // this process and remove the unowned stored copy. The original owner may
  // still complete the in-memory intent once during this session.
  static final Map<String, String> _sessionOnlyClaimOwners = <String, String>{};

  PendingActionIntent? get pending => _pending;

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
    if (_disposed) return;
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
    final previous = _pending;
    if (previous != null) {
      _sessionOnlyClaimOwners.remove(previous.identityKey);
    }
    _pending = stamped;
    _awaitingConfirmation = false;
    _sessionOnlyClaimOwners.remove(stamped.identityKey);
    _executedKeys.remove(stamped.identityKey);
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
          _awaitingConfirmation = true;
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

    final completed = await _service.isCompleted(intent);
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return null;
    if (completed || _executedKeys.contains(intent.identityKey)) {
      await _service.clear();
      if (_disposed || lifecycleEpoch != _lifecycleEpoch) return null;
      _pending = null;
      _awaitingConfirmation = false;
      notifyListeners();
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

    _pending = claimed;
    _awaitingConfirmation = true;
    notifyListeners();

    unawaited(_telemetry.trackPendingActionRestored(
      actionType: claimed.actionType.storageValue,
      targetType: claimed.targetType.storageValue,
      sourceScreen: claimed.sourceScreen,
    ));
    return claimed;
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

  Future<PendingActionIntent> _claim(
    PendingActionIntent intent,
    String? accountId,
  ) async {
    final owner = (accountId ?? '').trim();
    if (owner.isEmpty || (intent.capturedByUserId ?? '').trim().isNotEmpty) {
      return intent;
    }
    final claimed = intent.copyWith(capturedByUserId: owner);
    final saved = await _service.save(claimed);
    if (saved) {
      _sessionOnlyClaimOwners.remove(intent.identityKey);
    } else {
      _sessionOnlyClaimOwners[intent.identityKey] = owner;
      // Best effort: an unowned copy must not be claimable by another account.
      await _service.clearIfMatches(intent);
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
    // A credential that names no account can only be told apart by its epoch.
    bool sessionEnded() => sessionAtStart.isEmpty
        ? backendApi.authSessionEpoch != epochAtStart
        : !backendApi.isSessionOfAccount(sessionAtStart);
    final alreadyCompleted = await _service.isCompleted(intent);
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    final currentIntent = _pending;
    if (_currentUserId() != ownerAtStart ||
        sessionEnded() ||
        currentIntent == null ||
        currentIntent.identityKey != intent.identityKey ||
        !intent.isClaimableBy(ownerAtStart)) {
      _withdraw();
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }
    if (_executedKeys.contains(intent.identityKey) || alreadyCompleted) {
      await _finish(intent);
      return const PendingActionExecutionResult(PendingActionOutcome.completed);
    }

    _executing = true;
    _executedKeys.add(intent.identityKey);
    notifyListeners();
    if (_disposed ||
        lifecycleEpoch != _lifecycleEpoch ||
        _currentUserId() != ownerAtStart ||
        sessionEnded() ||
        _pending?.identityKey != intent.identityKey) {
      _executing = false;
      _executedKeys.remove(intent.identityKey);
      _withdraw();
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }

    PendingActionExecutionResult result;
    try {
      result = await _executor.execute(
        intent: intent,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      );
    } finally {
      if (!_disposed && lifecycleEpoch == _lifecycleEpoch) {
        _executing = false;
      }
    }

    if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
      return const PendingActionExecutionResult(PendingActionOutcome.cancelled);
    }

    if (result.outcome == PendingActionOutcome.cancelled) {
      _executedKeys.remove(intent.identityKey);
      if (!_disposed) notifyListeners();
      return result;
    }

    if (result.didSucceed) {
      _settled = intent;
      _lastSettled = intent;
      _lastSettledResult = result;
      _settledRevision += 1;
      await _service.markCompleted(intent);
      if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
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
      await _finish(intent);
      return result;
    }

    // A failed attempt must stay retryable: release the one-shot guard so the
    // visitor can confirm again once the cause is gone.
    _executedKeys.remove(intent.identityKey);
    unawaited(_telemetry.trackPendingActionFailed(
      actionType: intent.actionType.storageValue,
      targetType: intent.targetType.storageValue,
      failureStage: result.failureStage,
    ));

    if (result.outcome == PendingActionOutcome.targetUnavailable) {
      // The target is gone; keeping the intent would only re-offer a dead
      // action on every return to the screen.
      await _finish(intent);
    } else {
      // The stored copy is dropped now: a reload must never replay an attempt
      // the visitor has already seen fail. The in-memory copy stays so a
      // further confirm() can retry it, but the attempt is no longer offered
      // as awaiting confirmation: the host would re-open the sheet on top of
      // the failure feedback, which sits under it and never shows.
      _awaitingConfirmation = false;
      await _service.clear();
      if (_disposed || lifecycleEpoch != _lifecycleEpoch) {
        return const PendingActionExecutionResult(
          PendingActionOutcome.cancelled,
        );
      }
      notifyListeners();
    }
    return result;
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

  /// Visitor declined the continuation. Browsing context is untouched.
  Future<void> cancel() async {
    if (_disposed) return;
    final lifecycleEpoch = _lifecycleEpoch;
    final intent = _pending;
    await _service.clear();
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return;
    _pending = null;
    _awaitingConfirmation = false;
    if (intent != null) _sessionOnlyClaimOwners.remove(intent.identityKey);
    if (intent != null) _executedKeys.remove(intent.identityKey);
    notifyListeners();
  }

  /// Drops any captured intent without reporting a cancellation, e.g. on
  /// sign-out.
  Future<void> clear() async {
    if (_disposed) return;
    final lifecycleEpoch = _lifecycleEpoch;
    await _service.clear();
    if (_disposed || lifecycleEpoch != _lifecycleEpoch) return;
    if (_pending == null && !_awaitingConfirmation) return;
    final intent = _pending;
    _pending = null;
    _awaitingConfirmation = false;
    if (intent != null) _sessionOnlyClaimOwners.remove(intent.identityKey);
    notifyListeners();
  }

  /// The signed-in account, or null for a guest.
  String? _currentUserId() {
    return _identityOwner?.currentUser?.accountId;
  }

  Future<void> _finish(PendingActionIntent intent) async {
    await _service.clear();
    if (_disposed) return;
    _pending = null;
    _awaitingConfirmation = false;
    _sessionOnlyClaimOwners.remove(intent.identityKey);
    notifyListeners();
  }

  PendingActionMilestone? _milestoneFor(PendingActionType type) =>
      switch (type) {
        PendingActionType.save => PendingActionMilestone.save,
        PendingActionType.follow => PendingActionMilestone.follow,
        PendingActionType.contribute => PendingActionMilestone.contribution,
        PendingActionType.like => null,
        PendingActionType.comment => null,
        PendingActionType.supportContact ||
        PendingActionType.supportBug ||
        PendingActionType.supportReply =>
          null,
      };
}
