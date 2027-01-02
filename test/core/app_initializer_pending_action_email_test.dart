import 'package:art_kubus/core/app_initializer.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/signed_in_profile.dart';

class _CountingExecutor implements PendingActionExecutor {
  int calls = 0;

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async {
    calls += 1;
    return const PendingActionExecutionResult(PendingActionOutcome.completed);
  }
}

PendingActionIntent _saveIntent() => PendingActionIntent.create(
      actionType: PendingActionType.save,
      targetType: PendingActionTargetType.artwork,
      targetId: 'email-wait-artwork',
      returnRoute: '/a/email-wait-artwork',
      sourceScreen: 'map_marker',
    )!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PendingActionProvider actions;
  late _CountingExecutor executor;
  late ProfileProvider owner;
  late ArtworkProvider artworkProvider;
  late SavedItemsProvider savedItemsProvider;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.end();
    executor = _CountingExecutor();
    actions = PendingActionProvider(executor: executor);
    owner = signedInProfile(accountId: 'email-wait-owner');
    actions.bindIdentityOwner(owner);
    artworkProvider = ArtworkProvider();
    savedItemsProvider = SavedItemsProvider();
  });

  tearDown(() {
    actions.dispose();
    AccountSessionFixture.end();
  });

  Future<void> startWaitingAction() async {
    await actions.capture(_saveIntent());
    await actions.waitForEmailConfirmation();
  }

  test('unconfirmed and unknown email status keep the action waiting',
      () async {
    await startWaitingAction();

    await resumeWaitingPendingActionAfterEmailVerification(
      actions,
      readStatus: () async => <String, dynamic>{'emailVerified': false},
    );
    expect(actions.status, PendingActionStatus.waitingForEmail);

    await resumeWaitingPendingActionAfterEmailVerification(
      actions,
      readStatus: () async => <String, dynamic>{},
    );
    expect(actions.status, PendingActionStatus.waitingForEmail);
    expect(executor.calls, 0);
  });

  test('confirmed email releases the action, which executes once', () async {
    await startWaitingAction();
    var statusReads = 0;

    await resumeWaitingPendingActionAfterEmailVerification(
      actions,
      readStatus: () async {
        statusReads += 1;
        return <String, dynamic>{'emailVerified': true};
      },
    );
    expect(actions.status, PendingActionStatus.captured);

    await resumeWaitingPendingActionAfterEmailVerification(
      actions,
      readStatus: () async {
        statusReads += 1;
        return <String, dynamic>{'emailVerified': true};
      },
    );
    await actions.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await actions.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );

    expect(statusReads, 1, reason: 'a released action is no longer waiting');
    expect(executor.calls, 1);
    expect(actions.status, PendingActionStatus.done);
  });

  test('a failed status read keeps waiting and is retried on the next start',
      () async {
    await startWaitingAction();
    var statusReads = 0;

    await expectLater(
      resumeWaitingPendingActionAfterEmailVerification(
        actions,
        readStatus: () async {
          statusReads += 1;
          throw StateError('status unavailable');
        },
      ),
      throwsA(isA<StateError>()),
    );
    expect(actions.status, PendingActionStatus.waitingForEmail);

    await resumeWaitingPendingActionAfterEmailVerification(
      actions,
      readStatus: () async {
        statusReads += 1;
        return <String, dynamic>{'emailVerified': true};
      },
    );

    expect(statusReads, 2);
    expect(actions.status, PendingActionStatus.captured);
    expect(executor.calls, 0);
  });
}
