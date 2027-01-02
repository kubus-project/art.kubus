import 'dart:async';

import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/services/pending_action_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/signed_in_profile.dart';

/// Counts executions so "exactly once" is actually observable.
class RecordingExecutor implements PendingActionExecutor {
  RecordingExecutor({
    this.outcome = PendingActionOutcome.completed,
  });

  PendingActionOutcome outcome;
  int calls = 0;
  final List<PendingActionIntent> executed = <PendingActionIntent>[];

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async {
    calls += 1;
    executed.add(intent);
    return PendingActionExecutionResult(outcome);
  }
}

class _GatedExecutor implements PendingActionExecutor {
  final Completer<void> started = Completer<void>();
  final Completer<PendingActionExecutionResult> result =
      Completer<PendingActionExecutionResult>();
  int calls = 0;

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) {
    calls += 1;
    if (!started.isCompleted) started.complete();
    return result.future;
  }
}

class _GatedCompletionService extends PendingActionService {
  Completer<void>? completionCheckStarted;
  Completer<bool>? completionResult;

  @override
  Future<bool> isCompleted(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) {
    final result = completionResult;
    if (result == null) return super.isCompleted(intent, prefs: prefs);
    completionResult = null;
    completionCheckStarted?.complete();
    return result.future;
  }
}

class _FailedClaimSaveService extends PendingActionService {
  @override
  Future<bool> save(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) {
    if ((intent.capturedByUserId ?? '').trim().isNotEmpty) {
      return Future<bool>.value(false);
    }
    return super.save(intent, prefs: prefs);
  }

  @override
  Future<bool> clearIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async =>
      false;
}

class _HeldClearService extends PendingActionService {
  final Completer<bool> clearResult = Completer<bool>();
  final Completer<bool> declineRecorded = Completer<bool>();

  @override
  Future<bool> clearIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) =>
      clearResult.future;

  @override
  Future<bool> markDeclinedIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async {
    final recorded = await super.markDeclinedIfMatches(intent, prefs: prefs);
    if (!declineRecorded.isCompleted) declineRecorded.complete(recorded);
    return recorded;
  }
}

class _RefusingDeclineService extends PendingActionService {
  @override
  Future<bool> clearIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async =>
      false;

  @override
  Future<bool> markDeclinedIfMatches(
    PendingActionIntent intent, {
    SharedPreferences? prefs,
  }) async =>
      false;
}

PendingActionIntent _saveArtwork({
  String targetId = 'artwork-1',
  int minutesAgo = 0,
}) =>
    PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: targetId,
      returnRoute: '/a/$targetId',
      sourceScreen: 'map_marker',
      nowUtc: DateTime.now().toUtc().subtract(Duration(minutes: minutesAgo)),
    )!;

PendingActionIntent _likePost() => PendingActionIntent.create(
      actionType: PendingActionType.like,
      targetType: PendingActionTargetType.post,
      targetId: 'post-waiting-for-state',
      returnRoute: '/community/post/post-waiting-for-state',
      sourceScreen: 'pending_action_test',
    )!;

PendingActionIntent _commentPost() => PendingActionIntent.create(
      actionType: PendingActionType.comment,
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
      returnRoute: '/community/post/post-cross-tab',
      sourceScreen: 'community_post',
      draftText: 'Words before sign in',
      replyToCommentId: 'comment-parent',
      replyToAuthorName: 'Ana',
    )!;

PendingActionIntent _formEntry({
  required PendingActionType actionType,
  required String targetId,
  required String accountId,
  DateTime? nowUtc,
}) =>
    PendingActionIntent.create(
      nowUtc: nowUtc,
      actionType: actionType,
      targetType: actionType == PendingActionType.claimInstitution
          ? PendingActionTargetType.institution
          : PendingActionTargetType.marker,
      targetId: targetId,
      markerId: actionType == PendingActionType.claimMarker ? targetId : null,
      returnRoute: actionType == PendingActionType.claimInstitution
          ? '/en/institutions/$targetId'
          : '/map',
      sourceScreen: 'pending_action_entry_test',
    )!
        .copyWith(capturedByUserId: accountId);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingExecutor executor;
  late PendingActionProvider provider;
  // Built inside setUp: these construct BackendApiService, which needs to run
  // inside a test zone.
  late ArtworkProvider artworkProvider;
  late SavedItemsProvider savedItemsProvider;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    executor = RecordingExecutor();
    provider = PendingActionProvider(executor: executor);
    artworkProvider = ArtworkProvider();
    savedItemsProvider = SavedItemsProvider();
  });

  Future<PendingActionExecutionResult> confirm() => provider.confirm(
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      );

  test('capture persists the intent and does not await confirmation', () async {
    await provider.capture(_saveArtwork());

    expect(provider.pending, isNotNull);
    expect(provider.isAwaitingConfirmation, isFalse);
    expect(await const PendingActionService().read(), isNotNull);
  });

  test('email confirmation wait survives leaving and returning', () async {
    await provider.capture(_saveArtwork());

    await provider.waitForEmailConfirmation();
    await provider.clear();
    final fresh = PendingActionProvider(executor: executor);
    await fresh.restore();

    expect(fresh.status, PendingActionStatus.waitingForEmail);
    expect(fresh.pending?.targetId, 'artwork-1');
    expect(fresh.isAwaitingConfirmation, isFalse);

    await fresh.emailConfirmationArrived();
    expect(fresh.status, PendingActionStatus.captured);
  });

  test('restore surfaces the intent for confirmation without running it',
      () async {
    await provider.capture(_saveArtwork());
    final fresh = PendingActionProvider(executor: executor);

    final restored = await fresh.restore();

    expect(restored, isNotNull);
    expect(fresh.isAwaitingConfirmation, isTrue);
    // Crucially: restoring offers the action back, it never replays it.
    expect(executor.calls, 0);
  });

  test('confirming runs once and keeps the readable done receipt', () async {
    await provider.capture(_saveArtwork());
    await provider.restore();

    final result = await confirm();

    expect(result.didSucceed, isTrue);
    expect(executor.calls, 1);
    expect(provider.status, PendingActionStatus.done);
    expect(provider.pending?.targetId, 'artwork-1');
    expect(provider.isAwaitingConfirmation, isFalse);
    expect(
      (await const PendingActionService().read())?.status,
      PendingActionStatus.done,
    );
  });

  test('two providers confirm one kept comment action across tabs', () async {
    addTearDown(AccountSessionFixture.end);
    final gated = _GatedExecutor();
    final owner = signedInProfile(accountId: 'cross-tab-account');
    final first = PendingActionProvider(executor: gated)
      ..bindIdentityOwner(owner);
    final second = PendingActionProvider(executor: gated)
      ..bindIdentityOwner(owner);
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    await first.capture(_commentPost());
    expect(await first.restore(), isNotNull);
    expect(await second.restore(), isNotNull);

    final firstConfirmation = first.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    final secondConfirmation = second.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await gated.started.future;

    gated.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.entryRestored),
    );
    final results = await Future.wait(
      <Future<PendingActionExecutionResult>>[
        firstConfirmation,
        secondConfirmation,
      ],
    );
    expect(results, hasLength(2));
    expect(
      results.every(
        (result) =>
            result.didSucceed ||
            result.outcome == PendingActionOutcome.cancelled,
      ),
      isTrue,
    );
    expect(gated.calls, 1);
  });

  test('an abandoned comment claim reopens the entry point once', () async {
    addTearDown(AccountSessionFixture.end);
    executor.outcome = PendingActionOutcome.entryRestored;
    final service = const PendingActionService();
    final intent = _commentPost();
    final owner = signedInProfile(accountId: 'abandoned-claim-owner');
    addTearDown(owner.dispose);
    final subject = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(owner);
    await subject.capture(intent);
    final claimedIntent = subject.pending!;
    final now = DateTime.now().toUtc();
    final oldClaim = await service.claimExecution(
      intent: claimedIntent,
      nowUtc: now.subtract(const Duration(minutes: 3)),
    );
    expect(oldClaim.status, PendingActionClaimStatus.acquired);

    await subject.restore();

    final result = await subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );

    expect(result.outcome, PendingActionOutcome.entryRestored);
    expect(subject.status, PendingActionStatus.entryRestored);
    expect(
      subject.lastSettledResult?.outcome,
      PendingActionOutcome.entryRestored,
    );
    expect(executor.calls, 1);

    final stored = await service.read();
    expect(stored?.status, PendingActionStatus.entryRestored);
    expect(stored?.draftText, 'Words before sign in');
    expect(stored?.replyToCommentId, 'comment-parent');
    expect(stored?.replyToAuthorName, 'Ana');

    subject.dispose();
    final fresh = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(owner);
    addTearDown(fresh.dispose);
    await fresh.restore();
    final restored = fresh.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
    );
    expect(restored?.draftText, 'Words before sign in');
    expect(restored?.replyToCommentId, 'comment-parent');
    expect(restored?.replyToAuthorName, 'Ana');

    // Left unsent, the words come back on the next visit; deleted, they do not.
    PendingActionIntent? take() => fresh.takeRestoredCommentDraft(
          targetType: PendingActionTargetType.post,
          targetId: 'post-cross-tab',
        );
    expect(take(), isNull);
    await fresh.leaveRestoredCommentDraft(
      restored!,
      'Words, a little longer',
      replyToCommentId: 'comment-parent',
      replyToAuthorName: 'Ana',
    );
    expect(take()?.draftText, 'Words, a little longer');

    final otherOwner = signedInProfile(accountId: 'another-comment-owner');
    addTearDown(otherOwner.dispose);
    final other = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(otherOwner);
    addTearDown(other.dispose);
    await other.restore();
    expect(
      other.takeRestoredCommentDraft(
        targetType: PendingActionTargetType.post,
        targetId: 'post-cross-tab',
      ),
      isNull,
    );

    AccountSessionFixture.start(accountId: 'abandoned-claim-owner');
    await fresh.decline();
    expect(await service.read(), isNull, reason: 'Not now removes the draft');
  });

  test('form entry receipts stay stored until their owner takes them once',
      () async {
    addTearDown(AccountSessionFixture.end);
    final service = const PendingActionService();
    final owner = signedInProfile(accountId: 'form-entry-owner');
    addTearDown(owner.dispose);

    for (final (actionType, targetType, targetId)
        in const <(PendingActionType, PendingActionTargetType, String)>[
      (
        PendingActionType.claimInstitution,
        PendingActionTargetType.institution,
        'institution-form-entry',
      ),
      (
        PendingActionType.claimMarker,
        PendingActionTargetType.marker,
        'marker-claim-form-entry',
      ),
      (
        PendingActionType.addMarker,
        PendingActionTargetType.marker,
        'new-marker-form-entry',
      ),
    ]) {
      final intent = _formEntry(
        actionType: actionType,
        targetId: targetId,
        accountId: 'form-entry-owner',
      );
      await service.save(intent);
      await service.markCompleted(intent);

      final subject = PendingActionProvider(service: service)
        ..bindIdentityOwner(owner);
      addTearDown(subject.dispose);
      final restored = await subject.restore();

      expect(restored?.status, PendingActionStatus.done,
          reason: actionType.name);
      expect(
        await service.read(),
        isNotNull,
        reason: '${actionType.name} stays durable until its page takes it',
      );
      final taken = await subject.takeOpenEntry(
        actionType: actionType,
        targetType: targetType,
        targetId: targetId,
      );
      expect(taken?.identityKey, intent.identityKey, reason: actionType.name);
      expect(subject.pending, isNull, reason: actionType.name);
      expect(await service.read(), isNull, reason: actionType.name);
      expect(
        await subject.takeOpenEntry(
          actionType: actionType,
          targetType: targetType,
          targetId: targetId,
        ),
        isNull,
        reason: '${actionType.name} is taken once',
      );
    }
  });

  test('another account cannot take a completed form entry', () async {
    addTearDown(AccountSessionFixture.end);
    final service = const PendingActionService();
    final intent = _formEntry(
      actionType: PendingActionType.claimMarker,
      targetId: 'marker-owned-entry',
      accountId: 'form-entry-owner-a',
    );
    await service.save(intent);
    await service.markCompleted(intent);
    final otherAccount = signedInProfile(accountId: 'form-entry-owner-b');
    addTearDown(otherAccount.dispose);
    final subject = PendingActionProvider(service: service)
      ..bindIdentityOwner(otherAccount);
    addTearDown(subject.dispose);

    expect(await subject.restore(), isNull);
    expect(
      await subject.takeOpenEntry(
        actionType: PendingActionType.claimMarker,
        targetType: PendingActionTargetType.marker,
        targetId: 'marker-owned-entry',
      ),
      isNull,
    );
    expect((await service.read())?.capturedByUserId, 'form-entry-owner-a');
  });

  test('an untaken form entry expires after its 30-day owner window', () async {
    addTearDown(AccountSessionFixture.end);
    final service = const PendingActionService();
    final now = DateTime.now().toUtc();
    final expired = _formEntry(
      actionType: PendingActionType.addMarker,
      targetId: 'old-marker-form-entry',
      accountId: 'old-form-entry-owner',
      nowUtc: now.subtract(const Duration(days: 31)),
    ).copyWith(
      accountBoundAtUtc: now.subtract(const Duration(days: 31)),
    );
    await service.save(expired);
    await service.markCompleted(expired);
    final owner = signedInProfile(accountId: 'old-form-entry-owner');
    addTearDown(owner.dispose);
    final subject = PendingActionProvider(service: service)
      ..bindIdentityOwner(owner);
    addTearDown(subject.dispose);

    expect(
      await subject.takeOpenEntry(
        actionType: PendingActionType.addMarker,
        targetType: PendingActionTargetType.marker,
        targetId: 'old-marker-form-entry',
      ),
      isNull,
    );
    expect(subject.pending, isNull);
    expect(await service.read(), isNull);
  });

  test('only read-only entry actions get one expired claim recovery', () async {
    final service = const PendingActionService();
    final now = DateTime.now().toUtc();
    final entry = _commentPost().copyWith(capturedByUserId: 'account-a');
    await service.save(entry);
    final abandonedEntry = await service.claimExecution(
      intent: entry,
      nowUtc: now.subtract(const Duration(minutes: 3)),
    );
    final recoveredEntry = await service.claimExecution(
      intent: entry,
      nowUtc: now,
    );
    final exhaustedEntry = await service.claimExecution(
      intent: entry,
      nowUtc: now.add(const Duration(minutes: 3)),
    );

    expect(abandonedEntry.status, PendingActionClaimStatus.acquired);
    expect(recoveredEntry.status, PendingActionClaimStatus.acquired);
    expect(exhaustedEntry.status, PendingActionClaimStatus.abandoned);

    final write = _saveArtwork().copyWith(capturedByUserId: 'account-a');
    await service.save(write);
    final abandonedWrite = await service.claimExecution(
      intent: write,
      nowUtc: now.subtract(const Duration(minutes: 3)),
    );
    final stoppedWrite = await service.claimExecution(
      intent: write,
      nowUtc: now,
    );
    expect(abandonedWrite.status, PendingActionClaimStatus.acquired);
    expect(stoppedWrite.status, PendingActionClaimStatus.abandoned);
  });

  test('the same press cannot replace its completed receipt', () async {
    final press = _saveArtwork();
    await provider.capture(press);
    await provider.restore();
    await confirm();

    await provider.capture(press);
    await provider.restore();
    await confirm();

    expect(executor.calls, 1);
    expect(provider.status, PendingActionStatus.done);
  });

  test('disposing during confirmation cancels before completion is recorded',
      () async {
    final gatedExecutor = _GatedExecutor();
    final subject = PendingActionProvider(executor: gatedExecutor);
    var disposed = false;
    addTearDown(() {
      if (!disposed) subject.dispose();
    });
    await subject.capture(_saveArtwork());
    final intent = await subject.restore();
    expect(intent, isNotNull);
    var notifications = 0;
    subject.addListener(() => notifications++);

    final pending = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await gatedExecutor.started.future;
    subject.dispose();
    disposed = true;
    final notificationsAtDispose = notifications;
    gatedExecutor.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.completed),
    );

    final result = await pending;
    expect(result.outcome, PendingActionOutcome.cancelled);
    expect(notifications, notificationsAtDispose);
    expect(await const PendingActionService().isCompleted(intent!), isFalse);
    expect(subject.settledRevision, 0);
    expect(subject.lastSettled, isNull);
  });

  test('late executor result after account switch stays with its old account',
      () async {
    addTearDown(AccountSessionFixture.end);
    final gatedExecutor = _GatedExecutor();
    const service = PendingActionService();
    final ownerA = signedInProfile(accountId: 'late-action-owner-a');
    final subject = PendingActionProvider(
      service: service,
      executor: gatedExecutor,
    )..bindIdentityOwner(ownerA);
    addTearDown(subject.dispose);
    await subject.capture(_saveArtwork());
    final intent = await subject.restore();
    expect(intent, isNotNull);

    final confirmation = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await gatedExecutor.started.future;

    final ownerB = signedInProfile(accountId: 'late-action-owner-b');
    subject.bindIdentityOwner(ownerB);
    gatedExecutor.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.completed),
    );
    final lateResult = await confirmation;

    expect(lateResult.outcome, PendingActionOutcome.cancelled);
    expect(await service.isCompleted(intent!), isTrue);
    expect((await service.read())?.status, PendingActionStatus.done);
    expect(subject.lastSettled, isNull);

    final accountB = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(ownerB);
    addTearDown(accountB.dispose);
    expect(await accountB.restore(), isNull);
    expect((await service.read())?.capturedByUserId, 'late-action-owner-a');

    AccountSessionFixture.start(accountId: 'late-action-owner-a');
    subject.bindIdentityOwner(ownerA);
    expect(await subject.restore(), isNotNull);
    final ownerAReturn = await subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );

    expect(ownerAReturn.outcome, PendingActionOutcome.completed);
    expect(gatedExecutor.calls, 1,
        reason: 'A already ran the executor before B signed in');
    expect((await service.read())?.status, PendingActionStatus.done);
  });

  test('late success proves only the exact press after a replacement',
      () async {
    addTearDown(AccountSessionFixture.end);
    final gatedExecutor = _GatedExecutor();
    const service = PendingActionService();
    final ownerA = signedInProfile(accountId: 'late-proof-owner-a');
    addTearDown(ownerA.dispose);
    final pressA = _saveArtwork(minutesAgo: 2).copyWith(
      capturedByUserId: 'late-proof-owner-a',
    );
    final pressB = _saveArtwork(minutesAgo: 1).copyWith(
      capturedByUserId: 'late-proof-owner-b',
    );
    final subject = PendingActionProvider(
      service: service,
      executor: gatedExecutor,
    )..bindIdentityOwner(ownerA);
    addTearDown(subject.dispose);
    await subject.capture(pressA);
    final capturedA = await subject.restore();
    final confirmationA = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await gatedExecutor.started.future;

    AccountSessionFixture.start(accountId: 'late-proof-owner-b');
    final ownerB = signedInProfile(accountId: 'late-proof-owner-b');
    addTearDown(ownerB.dispose);
    final nextOwner = PendingActionProvider(
      service: service,
      executor: executor,
    )..bindIdentityOwner(ownerB);
    addTearDown(nextOwner.dispose);
    await nextOwner.capture(pressB);
    subject.bindIdentityOwner(ownerB);
    gatedExecutor.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.completed),
    );

    expect((await confirmationA).outcome, PendingActionOutcome.cancelled);
    expect(await service.isCompleted(capturedA!), isTrue);
    expect(await nextOwner.restore(), isNotNull);
    expect(nextOwner.status, PendingActionStatus.captured);
    expect(nextOwner.isAwaitingConfirmation, isTrue);

    final resultB = await nextOwner.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    expect(resultB.outcome, PendingActionOutcome.completed);
    expect(executor.calls, 1);
    expect((await service.read())?.isSameCapture(pressB), isTrue);
  });

  test('a newer press by the same owner survives an earlier late success',
      () async {
    addTearDown(AccountSessionFixture.end);
    const service = PendingActionService();
    final gatedExecutor = _GatedExecutor();
    final owner = signedInProfile(accountId: 'same-owner-press');
    addTearDown(owner.dispose);
    final pressA = _saveArtwork(minutesAgo: 2).copyWith(
      capturedByUserId: 'same-owner-press',
    );
    final pressB = _saveArtwork(minutesAgo: 1).copyWith(
      capturedByUserId: 'same-owner-press',
    );
    final subject = PendingActionProvider(
      service: service,
      executor: gatedExecutor,
    )..bindIdentityOwner(owner);
    addTearDown(subject.dispose);
    await subject.capture(pressA);
    final capturedA = await subject.restore();
    final confirmationA = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await gatedExecutor.started.future;

    await subject.capture(pressB);
    gatedExecutor.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.completed),
    );
    expect((await confirmationA).outcome, PendingActionOutcome.cancelled);

    final storedB = await service.read();
    expect(storedB?.isSameCapture(pressB), isTrue);
    expect(storedB?.status, PendingActionStatus.captured);
    expect(await service.isCompleted(capturedA!), isTrue);
    expect(await service.isCompleted(pressB), isFalse);

    final afterRestart = PendingActionProvider(
      service: service,
      executor: executor,
    )..bindIdentityOwner(owner);
    addTearDown(afterRestart.dispose);
    expect((await afterRestart.restore())?.isSameCapture(pressB), isTrue);
    final resultB = await afterRestart.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    expect(resultB.outcome, PendingActionOutcome.completed);
    expect(executor.calls, 1);
  });

  test('a post like read cannot write after another account signs in',
      () async {
    addTearDown(AccountSessionFixture.end);
    final ownerA = signedInProfile(accountId: 'post-like-owner-a');
    addTearDown(ownerA.dispose);
    final stateReadStarted = Completer<void>();
    final stateAnswer = Completer<PostLikeSnapshot?>();
    var likeWrites = 0;
    final realExecutor = PendingActionExecutor(
      loadPostLiked: (postId) {
        if (!stateReadStarted.isCompleted) stateReadStarted.complete();
        return stateAnswer.future;
      },
      likePost: (postId) async {
        likeWrites++;
        return const PostLikeMutationResult(accepted: true, likeCount: 1);
      },
    );
    final subject = PendingActionProvider(executor: realExecutor)
      ..bindIdentityOwner(ownerA);
    addTearDown(subject.dispose);
    await subject.capture(_likePost());
    await subject.restore();

    final confirmation = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await stateReadStarted.future;

    final ownerB = signedInProfile(accountId: 'post-like-owner-b');
    addTearDown(ownerB.dispose);
    subject.bindIdentityOwner(ownerB);
    stateAnswer.complete((isLiked: false, likeCount: 0));

    final result = await confirmation;

    expect(result.outcome, PendingActionOutcome.cancelled);
    expect(likeWrites, 0);
    expect(subject.lastSettled, isNull);
  });

  test('a same-person credential renewal keeps a held post-like read current',
      () async {
    addTearDown(AccountSessionFixture.end);
    final owner = signedInProfile(accountId: 'post-like-renewed-owner');
    addTearDown(owner.dispose);
    final stateReadStarted = Completer<void>();
    final stateAnswer = Completer<PostLikeSnapshot?>();
    var stateReads = 0;
    var likeWrites = 0;
    final realExecutor = PendingActionExecutor(
      loadPostLiked: (postId) async {
        stateReads++;
        if (stateReads == 1) {
          if (!stateReadStarted.isCompleted) stateReadStarted.complete();
          return stateAnswer.future;
        }
        return (isLiked: true, likeCount: 1);
      },
      likePost: (postId) async {
        likeWrites++;
        return const PostLikeMutationResult(accepted: true, likeCount: 1);
      },
    );
    final subject = PendingActionProvider(executor: realExecutor)
      ..bindIdentityOwner(owner);
    addTearDown(subject.dispose);
    await subject.capture(_likePost());
    await subject.restore();

    final confirmation = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await stateReadStarted.future;

    AccountSessionFixture.start(accountId: 'post-like-renewed-owner');
    stateAnswer.complete((isLiked: false, likeCount: 0));

    final result = await confirmation;

    expect(result.outcome, PendingActionOutcome.completed);
    expect(likeWrites, 1);
    expect(subject.lastSettled?.actionType, PendingActionType.like);
  });

  test('a second confirmation does not run the action again', () async {
    await provider.capture(_saveArtwork());
    await provider.restore();

    await confirm();
    final second = await confirm();

    expect(executor.calls, 1);
    // The repeat is reported as already-done rather than as a failure.
    expect(second.outcome, PendingActionOutcome.completed);
  });

  test('a restore after completion keeps the done receipt without re-offering',
      () async {
    await provider.capture(_saveArtwork());
    await provider.restore();
    await confirm();

    final fresh = PendingActionProvider(executor: executor);
    final restored = await fresh.restore();

    expect(restored?.status, PendingActionStatus.done);
    expect(fresh.status, PendingActionStatus.done);
    expect(fresh.isAwaitingConfirmation, isFalse);
    expect(executor.calls, 1);
  });

  test('a declined action is gone, for this start and the next', () async {
    await provider.capture(_saveArtwork());
    await provider.restore();

    await provider.decline();

    expect(executor.calls, 0);
    expect(provider.pending, isNull);
    expect(provider.isAwaitingConfirmation, isFalse);
    expect(await const PendingActionService().read(), isNull);
  });

  test('declining does not take away an action another tab kept since',
      () async {
    await provider.capture(_saveArtwork());
    final other = PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: 'artwork-2',
      returnRoute: '/a/artwork-2',
      sourceScreen: 'map_marker',
    )!;
    await const PendingActionService().save(other);

    await provider.decline();

    expect((await const PendingActionService().read())?.targetId, 'artwork-2');
  });

  test(
      'Not now blocks the action before storage settles and tombstones a refused removal',
      () async {
    final service = _HeldClearService();
    final declined =
        PendingActionProvider(service: service, executor: executor);
    addTearDown(declined.dispose);
    await declined.capture(_saveArtwork());
    await declined.restore();

    var forgotten = false;
    final ending = declined.decline().then((_) => forgotten = true);

    expect(declined.pending, isNull,
        reason: 'the page answers while storage is still answering');
    await Future<void>.delayed(Duration.zero);
    expect(forgotten, isFalse,
        reason: 'the refusal is not finished before the device forgot it');
    expect(executor.calls, 0);
    service.clearResult.complete(false);
    await ending;
    expect(service.declineRecorded.isCompleted, isTrue);

    final stored = await const PendingActionService().read();
    expect(stored?.status, PendingActionStatus.failed);
    expect(stored?.failureStage, 'declined');
    final fresh = PendingActionProvider(executor: executor);
    addTearDown(fresh.dispose);
    await fresh.restore();
    final result = await fresh.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    expect(result.didSucceed, isFalse);
    expect(executor.calls, 0,
        reason: 'a refused storage removal cannot replay the action');
  });

  test('Not now blocks that press for this run when both storage writes fail',
      () async {
    final service = _RefusingDeclineService();
    final declined =
        PendingActionProvider(service: service, executor: executor);
    addTearDown(declined.dispose);
    final press = _saveArtwork(targetId: 'refused-twice');
    await declined.capture(press);
    await declined.restore();

    await declined.decline();
    await Future<void>.delayed(Duration.zero);
    await declined.restore();
    await declined.capture(press);
    final result = await declined.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );

    expect(declined.pending, isNull);
    expect(result.didSucceed, isFalse);
    expect(executor.calls, 0);
  });

  test('after Not now the same thing can be pressed again', () async {
    final first = _saveArtwork();
    await provider.capture(first);
    await provider.decline();
    await Future<void>.delayed(const Duration(milliseconds: 2));

    final again = _saveArtwork();
    expect(again.identityKey, first.identityKey);
    await provider.capture(again);

    expect(provider.pending?.targetId, again.targetId);
    expect(
        (await const PendingActionService().read())?.targetId, again.targetId);
  });

  test('edited restored reply words and target survive a fresh provider',
      () async {
    final service = const PendingActionService();
    final owner = signedInProfile(accountId: 'reply-draft-owner');
    addTearDown(owner.dispose);
    final original = _commentPost().copyWith(
      status: PendingActionStatus.entryRestored,
      capturedByUserId: 'reply-draft-owner',
    );
    await service.save(original);

    final first = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(owner);
    addTearDown(first.dispose);
    await first.restore();
    final restored = first.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
    );
    await first.leaveRestoredCommentDraft(
      restored!,
      'Edited reply words',
      replyToCommentId: 'comment-new-parent',
      replyToAuthorName: 'Maja',
    );

    final second = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(owner);
    addTearDown(second.dispose);
    await second.restore();
    final edited = second.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
    );
    expect(edited?.draftText, 'Edited reply words');
    expect(edited?.replyToCommentId, 'comment-new-parent');
    expect(edited?.replyToAuthorName, 'Maja');

    await second.leaveRestoredCommentDraft(
      edited!,
      'Edited words without a reply target',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    final third = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(owner);
    addTearDown(third.dispose);
    await third.restore();
    final noTarget = third.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
    );
    expect(noTarget?.draftText, 'Edited words without a reply target');
    expect(noTarget?.replyToCommentId, isNull);
    expect(noTarget?.replyToAuthorName, isNull);

    await third.leaveRestoredCommentDraft(
      noTarget!,
      '   ',
      replyToCommentId: null,
      replyToAuthorName: null,
    );
    expect(await service.read(), isNull,
        reason: 'empty words end the kept action');
  });

  test('a confirmed old-account reply consumes its exact stored draft',
      () async {
    final service = const PendingActionService();
    final ownerA = signedInProfile(accountId: 'reply-owner-A');
    addTearDown(ownerA.dispose);
    final original = _commentPost().copyWith(
      status: PendingActionStatus.entryRestored,
      capturedByUserId: 'reply-owner-A',
    );
    await service.save(original);
    final pending = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(ownerA);
    addTearDown(pending.dispose);
    await pending.restore();
    final restored = pending.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
    );
    expect(restored, isNotNull);
    // A profile fixture brings its own session: the next person signs in here.
    final ownerB = signedInProfile(accountId: 'reply-owner-B');
    addTearDown(ownerB.dispose);
    pending.bindIdentityOwner(ownerB);
    await pending.restore();

    await pending.completeRestoredCommentDraft(restored!);

    expect(pending.pending, isNull,
        reason: 'the new account has no reply continuation');
    expect(await service.read(), isNull,
        reason: 'the accepted old-account reply is not offered again');
    final ownerAgain = signedInProfile(accountId: 'reply-owner-A');
    addTearDown(ownerAgain.dispose);
    final returning =
        PendingActionProvider(service: service, executor: executor)
          ..bindIdentityOwner(ownerAgain);
    addTearDown(returning.dispose);
    await returning.restore();
    expect(
      returning.takeRestoredCommentDraft(
        targetType: PendingActionTargetType.post,
        targetId: 'post-cross-tab',
      ),
      isNull,
      reason: 'returning to the sending account cannot submit the reply again',
    );
  });

  test(
      'an empty old-account composer cannot clear its kept draft after a switch',
      () async {
    final service = const PendingActionService();
    final ownerA = signedInProfile(accountId: 'reply-owner-A-empty');
    addTearDown(ownerA.dispose);
    final original = _commentPost().copyWith(
      status: PendingActionStatus.entryRestored,
      capturedByUserId: 'reply-owner-A-empty',
      draftText: 'Keep this reply',
      replyToCommentId: 'comment-original-parent',
      replyToAuthorName: 'Nina',
    );
    await service.save(original);
    final pending = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(ownerA);
    addTearDown(pending.dispose);
    await pending.restore();
    final restored = pending.takeRestoredCommentDraft(
      targetType: PendingActionTargetType.post,
      targetId: 'post-cross-tab',
    );

    final ownerB = signedInProfile(accountId: 'reply-owner-B-empty');
    addTearDown(ownerB.dispose);
    pending.bindIdentityOwner(ownerB);
    await pending.leaveRestoredCommentDraft(
      restored!,
      '   ',
      replyToCommentId: null,
      replyToAuthorName: null,
    );

    final kept = await service.read();
    expect(kept?.capturedByUserId, 'reply-owner-A-empty');
    expect(kept?.draftText, 'Keep this reply');
    expect(kept?.replyToCommentId, 'comment-original-parent');
    expect(kept?.replyToAuthorName, 'Nina');
  });

  test('a guest intent survives a restart inside its 24-hour window', () async {
    final stale = PendingActionIntent(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: 'artwork-1',
      returnRoute: '/a/artwork-1',
      sourceScreen: 'map_marker',
      createdAtUtc: DateTime.now().toUtc().subtract(const Duration(hours: 23)),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PendingActionService.storageKey, stale.encode());

    final restored = await provider.restore();

    expect(restored?.targetId, 'artwork-1');
    expect(executor.calls, 0);
  });

  test('a gone target becomes a readable action-specific failure', () async {
    executor.outcome = PendingActionOutcome.targetUnavailable;
    await provider.capture(_saveArtwork());
    await provider.restore();

    final result = await confirm();

    expect(result.outcome, PendingActionOutcome.targetUnavailable);
    expect(result.failureStage, 'target_unavailable');
    expect(provider.status, PendingActionStatus.failed);
    expect(provider.failureMessageId, 'pendingActionSaveFailed');
    expect(
      (await const PendingActionService().read())?.status,
      PendingActionStatus.failed,
    );
  });

  test('a failed attempt is retained and a deliberate new press retries',
      () async {
    executor.outcome = PendingActionOutcome.failed;
    await provider.capture(_saveArtwork());
    await provider.restore();

    final first = await confirm();
    expect(first.didSucceed, isFalse);
    expect(provider.status, PendingActionStatus.failed);

    executor.outcome = PendingActionOutcome.completed;
    await provider.capture(_saveArtwork());
    await provider.restore();
    final second = await confirm();

    expect(second.didSucceed, isTrue);
    expect(executor.calls, 2);
    expect(provider.status, PendingActionStatus.done);
  });

  test('an unauthorized replay is surfaced, not silently swallowed', () async {
    executor.outcome = PendingActionOutcome.unauthorized;
    await provider.capture(_saveArtwork());
    await provider.restore();

    final result = await confirm();

    expect(result.outcome, PendingActionOutcome.unauthorized);
    expect(result.failureStage, 'unauthorized');
  });

  test('capturing a new intent replaces the previous one', () async {
    await provider.capture(_saveArtwork(targetId: 'artwork-1'));
    await provider.capture(_saveArtwork(targetId: 'artwork-2'));

    expect(provider.pending!.targetId, 'artwork-2');
    final stored = await const PendingActionService().read();
    expect(stored!.targetId, 'artwork-2');
  });

  group('identity binding', () {
    tearDown(AccountSessionFixture.end);

    PendingActionProvider boundTo(ProfileProvider owner) =>
        PendingActionProvider(executor: executor)..bindIdentityOwner(owner);

    test('two tabs restored as guests leave a claimed action with account A',
        () async {
      addTearDown(AccountSessionFixture.end);
      final firstTab = PendingActionProvider(executor: executor);
      final secondTab = PendingActionProvider(executor: executor);
      addTearDown(firstTab.dispose);
      addTearDown(secondTab.dispose);

      await firstTab.capture(_saveArtwork());
      expect(await firstTab.restore(), isNotNull);
      expect(await secondTab.restore(), isNotNull);

      firstTab.bindIdentityOwner(signedInProfile(accountId: 'account-a'));
      final firstClaim = await firstTab.restore();
      secondTab.bindIdentityOwner(signedInProfile(accountId: 'account-b'));
      final secondClaim = await secondTab.restore();
      final secondConfirmation = await secondTab.confirm(
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      );

      expect(firstClaim?.capturedByUserId, 'account-a');
      expect(secondClaim, isNull);
      expect(secondTab.pending, isNull);
      expect(secondConfirmation.outcome, PendingActionOutcome.failed);
      expect(
        (await const PendingActionService().read())?.capturedByUserId,
        'account-a',
      );
      expect(executor.calls, 0);
    });

    test('a guest intent may be completed by the account they create',
        () async {
      await provider.capture(_saveArtwork());
      // The visitor signs up; an account now exists.
      final restored =
          await boundTo(signedInProfile(accountId: 'user-new')).restore();

      expect(restored, isNotNull);
    });

    test('a stored done or removed copy withdraws the restored tab', () async {
      final doneTab = PendingActionProvider(executor: executor);
      addTearDown(doneTab.dispose);
      await doneTab.capture(_saveArtwork());
      final doneIntent = await doneTab.restore();
      expect(doneIntent, isNotNull);
      await const PendingActionService().markCompleted(doneIntent!);
      doneTab.bindIdentityOwner(signedInProfile(accountId: 'account-a'));
      expect(await doneTab.restore(), isNull);
      expect(doneTab.pending, isNull);

      final removedTab = PendingActionProvider(executor: executor);
      addTearDown(removedTab.dispose);
      await removedTab.capture(_saveArtwork(targetId: 'removed-artwork'));
      expect(await removedTab.restore(), isNotNull);
      await const PendingActionService().clear();
      removedTab.bindIdentityOwner(signedInProfile(accountId: 'account-b'));
      expect(await removedTab.restore(), isNull);
      expect(removedTab.pending, isNull);
      expect(executor.calls, 0);
    });

    test('an intent captured while signed in is pinned to that account',
        () async {
      final a = boundTo(signedInProfile(accountId: 'user-a'));
      await a.capture(_saveArtwork());
      expect(a.pending!.capturedByUserId, 'user-a');

      // Someone else signs in on the same device.
      final other = boundTo(signedInProfile(accountId: 'user-b'));
      final restored = await other.restore();

      expect(restored, isNull, reason: 'must not cross an identity boundary');
      expect(other.isAwaitingConfirmation, isFalse);
      expect(executor.calls, 0);
      // Step 2, item 1: it waits for its owner instead of being dropped.
      expect(await const PendingActionService().read(), isNotNull);
      final back = boundTo(signedInProfile(accountId: 'user-a'));
      expect(await back.restore(), isNotNull);
    });

    test('a guest intent offered to an account is that account\'s', () async {
      await provider.capture(_saveArtwork());
      await boundTo(signedInProfile(accountId: 'user-a')).restore();

      final other = boundTo(signedInProfile(accountId: 'user-b'));
      expect(await other.restore(), isNull);
      expect((await const PendingActionService().read())!.capturedByUserId,
          'user-a');
    });

    test('claiming a guest intent starts the 30-day owner window', () async {
      final now = DateTime.now().toUtc();
      final guest = PendingActionIntent(
        actionType: PendingActionType.save,
        targetType: PendingActionTargetType.artwork,
        targetId: 'artwork-1',
        returnRoute: '/a/artwork-1',
        sourceScreen: 'map_marker',
        createdAtUtc: now.subtract(const Duration(hours: 23)),
      );
      await provider.capture(guest);

      final owner = boundTo(signedInProfile(accountId: 'user-a'));
      final restored = await owner.restore();
      final stored = await const PendingActionService().read();

      expect(restored?.capturedByUserId, 'user-a');
      expect(stored?.accountBoundAtUtc, isNotNull);
      expect(
        stored!.accountBoundAtUtc!.difference(now).inSeconds.abs(),
        lessThan(5),
      );
      expect(stored.isExpiredAt(now.add(const Duration(days: 29))), isFalse);
      expect(stored.isExpiredAt(now.add(const Duration(days: 31))), isTrue);

      final other = boundTo(signedInProfile(accountId: 'user-b'));
      expect(await other.restore(), isNull);
    });

    test('the same account still gets its own intent back', () async {
      final owner = signedInProfile(accountId: 'user-a');
      await boundTo(owner).capture(_saveArtwork());

      expect(await boundTo(owner).restore(), isNotNull);
    });

    test('a guest intent is not offered while nobody is signed in', () async {
      await provider.capture(_saveArtwork());

      final again = boundTo(signedInProfile(accountId: 'user-a'));
      AccountSessionFixture.end();

      expect(await again.restore(), isNull);
      expect(await const PendingActionService().read(), isNotNull);
    });

    test('nobody signed in claims nothing and drops nothing', () async {
      final owner = signedInProfile(accountId: 'user-a');
      await boundTo(owner).capture(_saveArtwork());

      AccountSessionFixture.end();
      final again = boundTo(owner);

      expect(await again.restore(), isNull);
      expect(await const PendingActionService().read(), isNotNull);
    });
  });

  test('leaving the provider keeps the stored intent for the account',
      () async {
    await provider.capture(_saveArtwork());

    await provider.clear();

    expect(provider.pending, isNull);
    expect(
      (await const PendingActionService().read())?.targetId,
      'artwork-1',
    );
  });

  test('confirm rechecks the intent owner after the completion check',
      () async {
    addTearDown(AccountSessionFixture.end);
    final service = _GatedCompletionService();
    final subject = PendingActionProvider(service: service, executor: executor);
    final ownerA = signedInProfile(accountId: 'owner-a');
    subject.bindIdentityOwner(ownerA);
    await subject.capture(_saveArtwork());
    await subject.restore();

    final checkStarted = Completer<void>();
    final completionResult = Completer<bool>();
    service
      ..completionCheckStarted = checkStarted
      ..completionResult = completionResult;
    final confirmation = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await checkStarted.future;

    subject.bindIdentityOwner(signedInProfile(accountId: 'owner-b'));
    completionResult.complete(false);
    final result = await confirmation;

    expect(result.outcome, PendingActionOutcome.cancelled);
    expect(executor.calls, 0);
  });

  test('concurrent confirmations share one failed result through its receipt',
      () async {
    addTearDown(AccountSessionFixture.end);
    final service = _GatedCompletionService();
    final gatedExecutor = _GatedExecutor();
    final subject = PendingActionProvider(
      service: service,
      executor: gatedExecutor,
    );
    addTearDown(subject.dispose);
    await subject.capture(_saveArtwork());
    await subject.restore();

    final checkStarted = Completer<void>();
    final checkResult = Completer<bool>();
    service
      ..completionCheckStarted = checkStarted
      ..completionResult = checkResult;
    final first = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await checkStarted.future;
    final second = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );

    expect(subject.isAwaitingConfirmation, isFalse);
    checkResult.complete(false);
    await gatedExecutor.started.future;
    gatedExecutor.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.failed),
    );
    final results = await Future.wait(<Future<PendingActionExecutionResult>>[
      first,
      second,
    ]);

    expect(identical(first, second), isTrue);
    expect(gatedExecutor.calls, 1);
    expect(
      results.map((result) => result.outcome),
      everyElement(PendingActionOutcome.failed),
    );
    expect(
      (await const PendingActionService().read())?.status,
      PendingActionStatus.failed,
    );
    expect(
      await const PendingActionService().isCompleted(subject.pending!),
      isFalse,
    );

    final fresh = PendingActionProvider(executor: executor);
    addTearDown(fresh.dispose);
    await fresh.restore();
    expect(fresh.status, PendingActionStatus.failed);
    expect(fresh.isAwaitingConfirmation, isFalse);
  });

  test('confirm stops when a credential without an account id is replaced',
      () async {
    addTearDown(AccountSessionFixture.end);
    final service = _GatedCompletionService();
    final subject = PendingActionProvider(service: service, executor: executor);
    subject.bindIdentityOwner(signedInProfile(accountId: 'owner-a'));
    BackendApiService().setAuthTokenForTesting('opaque-one');
    await subject.capture(_saveArtwork());
    await subject.restore();

    final checkStarted = Completer<void>();
    final completionResult = Completer<bool>();
    service
      ..completionCheckStarted = checkStarted
      ..completionResult = completionResult;
    final confirmation = subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await checkStarted.future;

    BackendApiService().refreshAuthSessionForTesting('opaque-two');
    completionResult.complete(false);
    final result = await confirmation;

    expect(result.outcome, PendingActionOutcome.cancelled);
    expect(executor.calls, 0);
  });

  test('failed claim persistence stays with its current session only',
      () async {
    addTearDown(AccountSessionFixture.end);
    final service = _FailedClaimSaveService();
    final subject = PendingActionProvider(service: service, executor: executor);
    await subject.capture(_saveArtwork());
    subject.bindIdentityOwner(signedInProfile(accountId: 'owner-a'));

    final restored = await subject.restore();
    final other = PendingActionProvider(service: service, executor: executor)
      ..bindIdentityOwner(signedInProfile(accountId: 'owner-b'));
    final offeredToOther = await other.restore();
    AccountSessionFixture.start(accountId: 'owner-a');
    final result = await subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );

    expect(restored, isNotNull,
        reason: 'the visitor who requested it may still finish this session');
    expect(offeredToOther, isNull);
    expect(result.didSucceed, isTrue);
    expect(executor.calls, 1);
  });

  test('an action reserved without storage waits for its owner', () async {
    addTearDown(AccountSessionFixture.end);
    final subject = PendingActionProvider(
      service: _FailedClaimSaveService(),
      executor: executor,
    )..bindIdentityOwner(signedInProfile(accountId: 'owner-b'));
    await subject.capture(_saveArtwork().copyWith(capturedByUserId: ''));
    await const PendingActionService().save(_saveArtwork());
    await subject.reserveFor('owner-a');
    await const PendingActionService().clear();

    expect(await subject.restore(), isNull, reason: 'owner-b is signed in');
    expect(subject.isAwaitingConfirmation, isFalse);

    subject.bindIdentityOwner(signedInProfile(accountId: 'owner-a'));
    expect(await subject.restore(), isNotNull);
    AccountSessionFixture.start(accountId: 'owner-a');
    final result = await subject.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    expect(result.didSucceed, isTrue);
    expect(executor.calls, 1);
  });
}
