import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/pending_action_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/pending_action_executor.dart';
import 'package:art_kubus/widgets/auth/pending_action_continuation.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingExecutor implements PendingActionExecutor {
  RecordingExecutor({this.outcome = PendingActionOutcome.completed});

  PendingActionOutcome outcome;
  int calls = 0;
  PendingActionIntent? lastIntent;

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) async {
    calls += 1;
    lastIntent = intent;
    return PendingActionExecutionResult(outcome);
  }
}

class _GatedExecutor implements PendingActionExecutor {
  final Completer<void> started = Completer<void>();
  final Completer<PendingActionExecutionResult> result =
      Completer<PendingActionExecutionResult>();

  @override
  Future<PendingActionExecutionResult> execute({
    required PendingActionIntent intent,
    required ArtworkProvider artworkProvider,
    required SavedItemsProvider savedItemsProvider,
    required bool Function() isStillCurrent,
  }) {
    if (!started.isCompleted) started.complete();
    return result.future;
  }
}

PendingActionIntent _intent({
  PendingActionType action = PendingActionType.save,
  PendingActionTargetType target = PendingActionTargetType.artwork,
  String targetId = 'target-1',
  String? label,
  DateTime? nowUtc,
}) =>
    PendingActionIntent.create(
      actionType: action,
      targetType: target,
      targetId: targetId,
      targetLabel: label,
      returnRoute: '/a/$targetId',
      sourceScreen: 'map_marker',
      nowUtc: nowUtc,
    )!;

Widget _host({
  required PendingActionProvider pendingActions,
  required ArtworkProvider artworkProvider,
  required SavedItemsProvider savedItemsProvider,
  Locale locale = const Locale('en'),
  Size size = const Size(390, 844),
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  // The host lives in MaterialApp.builder, above the Navigator, so it reaches
  // the navigator through this key — exactly as main.dart wires it.
  navigatorKey ??= GlobalKey<NavigatorState>();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PendingActionProvider>.value(
        value: pendingActions,
      ),
      ChangeNotifierProvider<ArtworkProvider>.value(value: artworkProvider),
      ChangeNotifierProvider<SavedItemsProvider>.value(
        value: savedItemsProvider,
      ),
    ],
    child: MaterialApp(
      locale: locale,
      navigatorKey: navigatorKey,
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQueryData(size: size),
        child: PendingActionContinuationHost(
          navigatorKey: navigatorKey,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const Scaffold(body: Center(child: Text('restored artwork'))),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingExecutor executor;
  late PendingActionProvider pendingActions;
  late ArtworkProvider artworkProvider;
  late SavedItemsProvider savedItemsProvider;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    executor = RecordingExecutor();
    pendingActions = PendingActionProvider(executor: executor);
    artworkProvider = ArtworkProvider();
    savedItemsProvider = SavedItemsProvider();
  });

  Future<void> pumpAndSettleConfirmation(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(PendingActionContinuationHost.settleDelay);
    await tester.pumpAndSettle();
  }

  testWidgets('offers the original action back after authentication', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pendingActions.capture(_intent(label: 'Blue Wall'));
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    expect(find.text("You're all set"), findsOneWidget);
    expect(find.text('Save this artwork?'), findsOneWidget);
    expect(find.text('Blue Wall'), findsOneWidget);
    // The entity underneath is still there — context was never lost.
    expect(find.text('restored artwork'), findsOneWidget);
    // Nothing has run yet.
    expect(executor.calls, 0);
  });

  testWidgets('institution save continuation uses institution wording', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pendingActions.capture(
      _intent(
        target: PendingActionTargetType.institution,
        label: 'Synthetic Museum',
      ),
    );
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    expect(find.text('Save this institution?'), findsOneWidget);
    expect(find.text('Synthetic Museum'), findsOneWidget);
    expect(executor.calls, 0);
  });

  testWidgets('institution save confirmation is localized in Slovene', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
        locale: const Locale('sl'),
      ),
    );

    await pendingActions.capture(
      _intent(
        target: PendingActionTargetType.institution,
        label: 'Synthetic Museum',
      ),
    );
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    expect(find.text('Želiš shraniti to institucijo?'), findsOneWidget);
    expect(find.text('Synthetic Museum'), findsOneWidget);
  });

  testWidgets('confirming applies the action exactly once', (tester) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pendingActions.capture(_intent());
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(executor.calls, 1);
    expect(find.text('Saved to your collection'), findsOneWidget);
    // What stays is the account's receipt: it never runs again.
    expect(pendingActions.pending?.status, PendingActionStatus.done);
    expect(pendingActions.isAwaitingConfirmation, isFalse);
  });

  testWidgets('cancelling the confirmation does not apply the action', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pendingActions.capture(_intent());
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    final words = find.descendant(
      of: find.text('Not now'),
      matching: find.byType(RichText),
    );
    final style = tester.widget<RichText>(words).text.style!;
    expect(style.color,
        KubusFamilyColors.of(tester.element(find.text('Not now'))).ink);
    expect(style.decoration, TextDecoration.underline);

    await tester.tap(find.widgetWithText(TextButton, 'Not now'));
    await tester.pumpAndSettle();

    expect(executor.calls, 0);
    expect(pendingActions.pending, isNull);
    expect(find.text('restored artwork'), findsOneWidget);
  });

  testWidgets('the question leaves when another action takes its place', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );
    await pendingActions.capture(_intent());
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);
    expect(find.text('Not now'), findsOneWidget);

    await pendingActions.capture(_intent(targetId: 'target-2'));
    await tester.pumpAndSettle();

    expect(find.text('Not now'), findsNothing);
    expect(find.text('restored artwork'), findsOneWidget);
    expect(pendingActions.pending!.targetId, 'target-2');
    expect(executor.calls, 0);
  });

  testWidgets('an automatic save hides the question while it is running', (
    tester,
  ) async {
    final gated = _GatedExecutor();
    final automaticActions = PendingActionProvider(executor: gated);
    addTearDown(automaticActions.dispose);
    await tester.pumpWidget(
      _host(
        pendingActions: automaticActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await automaticActions.capture(_intent(label: 'Blue Wall'));
    await automaticActions.restore();
    final running = automaticActions.confirm(
      artworkProvider: artworkProvider,
      savedItemsProvider: savedItemsProvider,
    );
    await gated.started.future;

    expect(automaticActions.isAwaitingConfirmation, isFalse);
    await tester.pump(PendingActionContinuationHost.settleDelay);
    expect(find.text('Save this artwork?'), findsNothing);

    gated.result.complete(
      const PendingActionExecutionResult(PendingActionOutcome.completed),
    );
    await running;
    await tester.pumpAndSettle();
    expect(automaticActions.status, PendingActionStatus.done);
    expect(find.text('Save this artwork?'), findsNothing);
  });

  for (final decision in <String>['Yes', 'Not now']) {
    for (final nextTargetId in <String>['target-2', 'target-1']) {
      testWidgets(
        '$decision on a replaced question leaves the new press alone '
        '($nextTargetId)',
        (tester) async {
          await tester.pumpWidget(
            _host(
              pendingActions: pendingActions,
              artworkProvider: artworkProvider,
              savedItemsProvider: savedItemsProvider,
            ),
          );
          final oldPress = _intent(label: 'Old target');
          await pendingActions.capture(oldPress);
          await pendingActions.restore();
          await pumpAndSettleConfirmation(tester);

          final VoidCallback staleDecision = decision == 'Yes'
              ? tester
                  .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Save'),
                  )
                  .onPressed!
              : tester
                  .widget<TextButton>(
                    find.widgetWithText(TextButton, 'Not now'),
                  )
                  .onPressed!;
          final newPress = _intent(
            targetId: nextTargetId,
            label: 'New target',
            nowUtc: DateTime.utc(2030, 1, 1),
          );
          await pendingActions.capture(newPress);
          await pendingActions.restore();

          staleDecision();
          await tester.pumpAndSettle();
          expect(executor.calls, 0);
          expect(pendingActions.pending?.isSameCapture(newPress), isTrue);
          expect(find.text('Old target'), findsNothing);
          expect(find.byType(SnackBar), findsNothing);

          await tester.pump(PendingActionContinuationHost.settleDelay);
          await tester.pumpAndSettle();
          expect(find.text('New target'), findsOneWidget);
          expect(executor.calls, 0);
          expect(pendingActions.pending?.isSameCapture(newPress), isTrue);
        },
      );
    }
  }

  testWidgets(
    'a route swap under the sheet keeps the action and offers it again',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _host(
          pendingActions: pendingActions,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
          navigatorKey: navigatorKey,
        ),
      );

      await pendingActions.capture(_intent(label: 'Blue Wall'));
      await pendingActions.restore();
      await pumpAndSettleConfirmation(tester);
      expect(find.text('Save this artwork?'), findsOneWidget);

      // Post-authentication navigation finishing late replaces the screen the
      // sheet was opened over. The visitor did not decide anything.
      navigatorKey.currentState!.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              const Scaffold(body: Center(child: Text('final artwork'))),
        ),
      );
      await tester.pumpAndSettle();

      expect(pendingActions.pending, isNotNull);
      expect(executor.calls, 0);

      await tester.pump(PendingActionContinuationHost.settleDelay);
      await tester.pumpAndSettle();

      expect(find.text('final artwork'), findsOneWidget);
      expect(find.text('Save this artwork?'), findsOneWidget);
      expect(find.text('Blue Wall'), findsOneWidget);

      // The re-offered sheet still works exactly once.
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(executor.calls, 1);
      expect(pendingActions.pending?.status, PendingActionStatus.done);
      expect(pendingActions.isAwaitingConfirmation, isFalse);
    },
  );

  testWidgets(
    'repeated interruptions stop re-offering but never drop the action',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _host(
          pendingActions: pendingActions,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
          navigatorKey: navigatorKey,
        ),
      );

      await pendingActions.capture(_intent());
      await pendingActions.restore();
      await pumpAndSettleConfirmation(tester);

      var swaps = 0;
      while (
          find.text('Save this artwork?').evaluate().isNotEmpty && swaps < 10) {
        navigatorKey.currentState!.pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(body: Center(child: Text('swap $swaps'))),
          ),
        );
        swaps += 1;
        await tester.pumpAndSettle();
        await tester.pump(PendingActionContinuationHost.settleDelay);
        await tester.pumpAndSettle();
      }

      // The cap is finite: the sheet stops reappearing well before ten swaps...
      expect(swaps, lessThan(10));
      expect(find.text('Save this artwork?'), findsNothing);

      // ...and an unrelated rebuild of the host must not start a fresh round.
      tester
          .element(find.byType(PendingActionContinuationHost))
          .markNeedsBuild();
      await tester.pump(PendingActionContinuationHost.settleDelay);
      await tester.pumpAndSettle();
      expect(find.text('Save this artwork?'), findsNothing);
      // ...and the visitor's action is neither executed nor discarded.
      expect(pendingActions.pending, isNotNull);
      expect(executor.calls, 0);
    },
  );

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('a tap on the question itself keeps it at ${size.width}', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(
          pendingActions: pendingActions,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
          size: size,
        ),
      );

      await pendingActions.capture(_intent(label: 'Blue Wall'));
      await pendingActions.restore();
      await pumpAndSettleConfirmation(tester);

      for (final words in ['Save this artwork?', 'Blue Wall']) {
        await tester.tap(find.text(words));
        await tester.pumpAndSettle();
        expect(find.text('Save this artwork?'), findsOneWidget);
        expect(pendingActions.pending, isNotNull);
      }

      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
      expect(find.text('Save this artwork?'), findsNothing);
      expect(pendingActions.pending, isNull);
      expect(executor.calls, 0);
    });
  }

  testWidgets('tapping outside the sheet is a decision to decline', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pendingActions.capture(_intent());
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();

    expect(find.text('Save this artwork?'), findsNothing);
    expect(executor.calls, 0);
    expect(pendingActions.pending, isNull);
  });

  testWidgets(
    'a gone target explains what changed instead of failing silently',
    (tester) async {
      executor.outcome = PendingActionOutcome.targetUnavailable;
      await tester.pumpWidget(
        _host(
          pendingActions: pendingActions,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
        ),
      );

      await pendingActions.capture(_intent());
      await pendingActions.restore();
      await pumpAndSettleConfirmation(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining('no longer available'), findsOneWidget);
    },
  );

  testWidgets('a cancelled action stays pending without a snackbar', (
    tester,
  ) async {
    executor.outcome = PendingActionOutcome.cancelled;
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pendingActions.capture(_intent());
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.pump(PendingActionContinuationHost.settleDelay);
    await tester.pumpAndSettle();

    expect(executor.calls, 1);
    expect(pendingActions.pending, isNotNull);
    expect(pendingActions.settledRevision, 0);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'Not now'));
    await tester.pumpAndSettle();
  });

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('the follow confirmation uses the neutral account name $locale',
        (tester) async {
      await tester.pumpWidget(
        _host(
          pendingActions: pendingActions,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
          locale: locale,
        ),
      );

      await pendingActions.capture(
        _intent(
          action: PendingActionType.follow,
          target: PendingActionTargetType.user,
        ),
      );
      await pendingActions.restore();
      await pumpAndSettleConfirmation(tester);

      final l10n = AppLocalizations.of(
          tester.element(find.byType(PendingActionContinuationHost)))!;
      expect(find.text(l10n.activationConfirmFollow), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, l10n.commonFollow));
      await tester.pumpAndSettle();
      expect(find.text(l10n.activationActionFollowedToast), findsOneWidget);
    });
  }

  for (final locale in const <Locale>[Locale('en'), Locale('sl')]) {
    testWidgets('an exhibition confirmation keeps its record kind $locale',
        (tester) async {
      await tester.pumpWidget(
        _host(
          pendingActions: pendingActions,
          artworkProvider: artworkProvider,
          savedItemsProvider: savedItemsProvider,
          locale: locale,
        ),
      );

      await pendingActions.capture(
        _intent(
          action: PendingActionType.save,
          target: PendingActionTargetType.exhibition,
          label: 'Light over water',
        ),
      );
      await pendingActions.restore();
      await pumpAndSettleConfirmation(tester);

      final l10n = AppLocalizations.of(
          tester.element(find.byType(PendingActionContinuationHost)))!;
      expect(find.text(l10n.activationConfirmSaveExhibition), findsOneWidget);
      expect(find.text('Light over water'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, l10n.commonSave));
      await tester.pumpAndSettle();
      expect(
          executor.lastIntent?.targetType, PendingActionTargetType.exhibition);
    });
  }

  testWidgets('renders in Slovenian without overflowing a narrow phone', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
        locale: const Locale('sl'),
        size: const Size(360, 740),
      ),
    );

    await pendingActions.capture(_intent(label: 'Modra stena'));
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    expect(find.text('Vse je pripravljeno'), findsOneWidget);
    expect(find.text('Želiš shraniti to umetnino?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders on a desktop viewport', (tester) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
        size: const Size(1440, 900),
      ),
    );

    await pendingActions.capture(_intent());
    await pendingActions.restore();
    await pumpAndSettleConfirmation(tester);

    expect(find.text('Save this artwork?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows nothing when there is no pending action', (tester) async {
    await tester.pumpWidget(
      _host(
        pendingActions: pendingActions,
        artworkProvider: artworkProvider,
        savedItemsProvider: savedItemsProvider,
      ),
    );

    await pumpAndSettleConfirmation(tester);

    expect(find.text("You're all set"), findsNothing);
    expect(find.text('restored artwork'), findsOneWidget);
  });
}
