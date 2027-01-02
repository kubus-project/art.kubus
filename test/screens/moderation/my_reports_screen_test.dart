import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/moderation/my_reports_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/content_report_service.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeService extends ContentReportService {
  _FakeService({
    this.reports = const [],
    this.decisions = const [],
    this.loadOutcome,
    this.failAfterFirstLoad = false,
    this.appealOutcome = ModerationActionOutcome.done,
  });

  final List<ReporterReport> reports;
  final List<DecisionAboutMe> decisions;
  final ModerationActionOutcome? loadOutcome;
  final bool failAfterFirstLoad;
  ModerationActionOutcome appealOutcome;
  final List<String> calls = [];
  int loadCalls = 0;
  Completer<void>? hold;
  Completer<ModerationActionOutcome>? appealHold;

  @override
  Future<ModerationLoadResult> load() async {
    await hold?.future;
    final failure = loadOutcome ??
        (failAfterFirstLoad && loadCalls > 0
            ? ModerationActionOutcome.failed
            : null);
    loadCalls++;
    if (failure != null) return ModerationLoadResult.failed(failure);
    return ModerationLoadResult.loaded(
        ModerationOverview(reports: reports, decisions: decisions));
  }

  @override
  Future<ModerationActionOutcome> requestReconsideration(String reportId,
      {String? note}) async {
    calls.add('reconsider:$reportId:${note ?? ''}');
    return ModerationActionOutcome.done;
  }

  @override
  Future<ModerationActionOutcome> appeal(String reportId,
      {required String note}) async {
    calls.add('appeal:$reportId:$note');
    return appealHold?.future ?? Future.value(appealOutcome);
  }
}

ReporterReport _report({
  String id = 'r1',
  String status = 'resolved',
  String? outcome = 'content_removed',
  String? reason = 'Removed after review.',
  bool reconsidered = false,
  DateTime? createdAt,
}) =>
    ReporterReport(
      id: id,
      targetType: 'post',
      reasonCode: 'spam',
      status: status,
      outcome: outcome,
      outcomeReason: reason,
      decidedAt: null,
      reconsiderationRequested: reconsidered,
      createdAt: createdAt,
    );

DecisionAboutMe _decision({
  String id = 'd1',
  bool appealed = false,
  String? result,
  String? contentState,
  String? reinstatement,
  DateTime? decidedAt,
}) =>
    DecisionAboutMe(
      id: id,
      targetType: 'post',
      outcome: 'content_removed',
      statementOfReasons: 'Your post broke the posting rules.',
      decidedAt: decidedAt,
      appealRequested: appealed,
      appealResult: result,
      appealResultReason: result == null ? null : 'Reviewed again.',
      contentState: contentState,
      reinstatement: reinstatement,
    );

Future<void> _pump(
  WidgetTester tester,
  ContentReportService service, {
  Locale locale = const Locale('en'),
  Size size = const Size(900, 1800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: MyReportsScreen(service: service),
    routes: <String, WidgetBuilder>{
      '/sign-in': (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Return to reports'),
              ),
            ),
          ),
    },
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(MyReportsScreen.forgetUnsentNotes);

  testWidgets('shows decisions about the person and the reports they filed',
      (tester) async {
    await _pump(
        tester, _FakeService(reports: [_report()], decisions: [_decision()]));
    expect(find.text('Decisions about your content'), findsOneWidget);
    expect(find.textContaining('Your post broke the posting rules.'),
        findsOneWidget);
    expect(find.text('Reports you filed'), findsOneWidget);
    expect(find.textContaining('Removed after review.'), findsOneWidget);
    expect(find.text('Appeal this decision'), findsOneWidget);
    expect(find.text('Ask for a second look'), findsOneWidget);
  });

  testWidgets('one empty part is one quiet line under its heading',
      (tester) async {
    await _pump(tester, _FakeService(reports: [_report()]));
    expect(find.text('No decision affects your content.'), findsOneWidget);
    expect(find.text('You have not filed any reports.'), findsNothing);
  });

  // R57: with both parts empty the page says one sentence.
  testWidgets('with nothing at all the page says one sentence', (tester) async {
    await _pump(tester, _FakeService());
    expect(
        find.text(
            'No decision is about you and you have not reported anything.'),
        findsOneWidget);
    expect(find.text('Decisions about your content'), findsNothing);
  });

  testWidgets('an entry leads with the day of the decision, else says Sent',
      (tester) async {
    await _pump(
        tester,
        _FakeService(
          reports: [
            _report(id: 'sent', createdAt: DateTime(2026, 12, 7, 12)),
          ],
          decisions: [_decision(decidedAt: DateTime(2026, 11, 28, 12))],
        ));
    expect(find.text('28'), findsOneWidget);
    expect(find.text('Nov'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
  });

  testWidgets('a day taller than its words keeps the next entry away',
      (tester) async {
    // On wide windows the day hangs beside the words, and one word is shorter.
    for (final width in [900.0, 1440.0]) {
      await _pump(
        tester,
        _FakeService(reports: [
          _report(
              id: 'short',
              status: 'pending',
              outcome: null,
              reason: null,
              createdAt: DateTime(2026, 12, 29)),
          _report(id: 'next', createdAt: DateTime(2026, 12, 10)),
        ]),
        size: Size(width, 900),
      );
      final short = find.byKey(const ValueKey('my-report-short'));
      final next = find.byKey(const ValueKey('my-report-next'));
      final day = find.descendant(of: short, matching: find.text('29'));
      expect(
        tester.getTopLeft(next).dy - tester.getBottomLeft(day).dy,
        greaterThanOrEqualTo(55),
        reason: 'width $width',
      );
    }
  });

  testWidgets('a typed note is not lost by a press outside: it asks',
      (tester) async {
    final service = _FakeService(decisions: [_decision()]);
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    final note = find.byKey(const ValueKey<String>('moderation-note'));
    await tester.enterText(note, 'My own photo.');
    await tester.pump();

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Leave without sending?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(note).controller!.text, 'My own photo.');

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(note, findsNothing);
    expect(service.calls, isEmpty);
  });

  testWidgets('another account is not asked about the first one\'s note',
      (tester) async {
    await _pump(tester, _FakeService(decisions: [_decision()]));
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey<String>('moderation-note')), 'Mine.');
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Leave without sending?'), findsOneWidget);

    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    expect(find.text('Leave without sending?'), findsNothing);
    expect(find.byKey(const ValueKey<String>('moderation-note')), findsNothing);
  });

  testWidgets('the note sheet offers no handle: it cannot be dragged',
      (tester) async {
    await _pump(tester, _FakeService(decisions: [_decision()]));
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<BackdropGlassSheet>(find.byType(BackdropGlassSheet))
            .showHandle,
        isFalse);
  });

  testWidgets('another account never sees the page before its own read',
      (tester) async {
    final service = _FakeService(decisions: [_decision()]);
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();

    service.hold = Completer<void>();
    AccountIdentity.notifyListenersChanged();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Your post broke'), findsNothing);
    expect(find.byKey(const ValueKey<String>('moderation-note')), findsNothing);
    service.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Your post broke'), findsOneWidget);
  });

  testWidgets('an appeal cannot be sent without an explanation',
      (tester) async {
    final service = _FakeService(decisions: [_decision()]);
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();

    final send = find.byKey(const ValueKey<String>('moderation-note-send'));
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.enterText(
        find.byKey(const ValueKey<String>('moderation-note')),
        'This post was my own work.');
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(service.calls, ['appeal:d1:This post was my own work.']);
    expect(find.text('Sent.'), findsOneWidget);
  });

  Future<void> sendAppeal(WidgetTester tester, String text) async {
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey<String>('moderation-note')), text);
    await tester.pump();
    await tester
        .tap(find.byKey(const ValueKey<String>('moderation-note-send')));
    await tester.pumpAndSettle();
  }

  Future<String> reopenedNote(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    return tester
        .widget<TextField>(
            find.byKey(const ValueKey<String>('moderation-note')))
        .controller!
        .text;
  }

  testWidgets('a note that could not be sent is still there', (tester) async {
    final service = _FakeService(
      decisions: [_decision()],
      appealOutcome: ModerationActionOutcome.failed,
    );
    await _pump(tester, service);
    await sendAppeal(tester, 'A long explanation.');
    expect(await reopenedNote(tester), 'A long explanation.');

    // Sent in the end: the next sheet is empty.
    service.appealOutcome = ModerationActionOutcome.done;
    await tester
        .tap(find.byKey(const ValueKey<String>('moderation-note-send')));
    await tester.pumpAndSettle();
    expect(await reopenedNote(tester), isEmpty);
  });

  testWidgets('a note held back by the rate limit is kept and says why',
      (tester) async {
    final service = _FakeService(
      decisions: [_decision()],
      appealOutcome: ModerationActionOutcome.tooManyRequests,
    );
    await _pump(tester, service);
    await sendAppeal(tester, 'A long explanation.');
    expect(find.text('Too many requests. Please try again later.'),
        findsOneWidget);
    expect(await reopenedNote(tester), 'A long explanation.');
  });

  testWidgets('a kept note does not pass to another account', (tester) async {
    await _pump(
        tester,
        _FakeService(
          decisions: [_decision()],
          appealOutcome: ModerationActionOutcome.failed,
        ));
    await sendAppeal(tester, 'Mine only.');
    AccountIdentity.notifyListenersChanged();
    await tester.pumpAndSettle();
    expect(await reopenedNote(tester), isEmpty);
  });

  testWidgets('a kept note that is left on purpose is gone', (tester) async {
    await _pump(
        tester,
        _FakeService(
          decisions: [_decision()],
          appealOutcome: ModerationActionOutcome.failed,
        ));
    await sendAppeal(tester, 'Not any more.');
    expect(await reopenedNote(tester), 'Not any more.');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(await reopenedNote(tester), isEmpty);
  });

  testWidgets('a second look can be asked for without a note', (tester) async {
    final service = _FakeService(reports: [_report()]);
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('reconsider-r1')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('moderation-note-send')));
    await tester.pumpAndSettle();
    expect(service.calls, ['reconsider:r1:']);
  });

  testWidgets('already-requested items offer no second action', (tester) async {
    await _pump(
        tester,
        _FakeService(
          reports: [_report(reconsidered: true)],
          decisions: [_decision(appealed: true)],
        ));
    expect(find.text('Appeal sent'), findsOneWidget);
    expect(find.text('Second look requested'), findsOneWidget);
    expect(find.text('Appeal this decision'), findsNothing);
    expect(find.text('Ask for a second look'), findsNothing);
  });

  testWidgets('a decided appeal shows its result and reasons', (tester) async {
    await _pump(
        tester,
        _FakeService(
            decisions: [_decision(appealed: true, result: 'reversed')]));
    expect(find.text('Appeal result: decision reversed'), findsOneWidget);
    expect(find.textContaining('Reviewed again.'), findsOneWidget);
  });

  testWidgets('a refused appeal explains why and does not claim success',
      (tester) async {
    final service = _FakeService(
      decisions: [_decision()],
      appealOutcome: ModerationActionOutcome.alreadyDone,
    );
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey<String>('moderation-note')), 'Please look.');
    await tester.pump();
    await tester
        .tap(find.byKey(const ValueKey<String>('moderation-note-send')));
    await tester.pumpAndSettle();
    expect(find.text('This was already sent.'), findsOneWidget);
    expect(find.text('Sent.'), findsNothing);
  });

  testWidgets('a signed-out person can sign in and return to reports',
      (tester) async {
    await _pump(tester,
        _FakeService(loadOutcome: ModerationActionOutcome.signInRequired));
    expect(find.text('Sign in to see your reports and decisions.'),
        findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Return to reports'), findsOneWidget);
    await tester.tap(find.text('Return to reports'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see your reports and decisions.'),
        findsOneWidget);
    expect(find.byType(MyReportsScreen), findsOneWidget);
  });

  testWidgets('a failed load is explained and can be retried', (tester) async {
    await _pump(
        tester, _FakeService(loadOutcome: ModerationActionOutcome.failed));
    expect(
        find.text('Could not load your reports. Try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a failed refresh keeps same-account rows under its problem',
      (tester) async {
    final service = _FakeService(
      decisions: [_decision()],
      failAfterFirstLoad: true,
    );
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('moderation-note')),
      'Please review this again.',
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey<String>('moderation-note-send')),
    );
    await tester.pumpAndSettle();

    expect(
        find.text('Could not load your reports. Try again.'), findsOneWidget);
    final problem = find.text('Could not load your reports. Try again.');
    final retained = find.textContaining('Your post broke the posting rules.');
    expect(retained, findsOneWidget);
    expect(
      tester.getTopLeft(retained).dy,
      greaterThan(tester.getBottomLeft(problem).dy),
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('appeal-d1')), findsOneWidget);
    expect(service.loadCalls, 2);
  });

  testWidgets('says what happened to the content itself', (tester) async {
    await _pump(
        tester,
        _FakeService(decisions: [
          _decision(id: 'a', contentState: 'restricted'),
          _decision(
              id: 'b',
              appealed: true,
              result: 'reversed',
              contentState: 'restricted',
              reinstatement: 'under_review'),
          _decision(
              id: 'c',
              appealed: true,
              result: 'reversed',
              contentState: 'restored',
              reinstatement: 'restored'),
          _decision(id: 'd'),
        ]));
    expect(find.text('This content is not shown publicly.'), findsOneWidget);
    expect(
        find.text(
            'The content has not been restored yet; restoring it is under review.'),
        findsOneWidget);
    expect(find.text('This content was restored.'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('content-state-d')), findsNothing);
  });

  testWidgets('content state in Slovenian', (tester) async {
    await _pump(
        tester,
        _FakeService(decisions: [
          _decision(id: 'a', contentState: 'restricted'),
          _decision(
              id: 'c',
              appealed: true,
              result: 'reversed',
              contentState: 'restored',
              reinstatement: 'restored'),
        ]),
        locale: const Locale('sl'));
    expect(find.text('Ta vsebina ni javno prikazana.'), findsOneWidget);
    expect(find.text('Ta vsebina je bila obnovljena.'), findsOneWidget);
  });

  testWidgets('Slovenian copy', (tester) async {
    await _pump(
        tester, _FakeService(reports: [_report()], decisions: [_decision()]),
        locale: const Locale('sl'));
    expect(find.text('Odločitve o tvoji vsebini'), findsOneWidget);
    expect(find.text('Tvoje oddane prijave'), findsOneWidget);
    expect(find.text('Pritoži se na odločitev'), findsOneWidget);
    expect(find.text('Zaprosi za ponovni pregled'), findsOneWidget);
    expect(find.textContaining('Vsebina odstranjena'), findsWidgets);
  });

  /// The appeal is still on its way when the page is left.
  Future<_FakeService> leaveWhileSending(WidgetTester tester) async {
    final service = _FakeService(decisions: [_decision()]);
    service.appealHold = Completer<ModerationActionOutcome>();
    await _pump(tester, service);
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey<String>('moderation-note')), 'My side.');
    await tester.pump();
    await tester
        .tap(find.byKey(const ValueKey<String>('moderation-note-send')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    return service;
  }

  Future<String> openNote(WidgetTester tester) async {
    await _pump(tester, _FakeService(decisions: [_decision()]));
    await tester.tap(find.byKey(const ValueKey<String>('appeal-d1')));
    await tester.pumpAndSettle();
    return tester
        .widget<TextField>(
            find.byKey(const ValueKey<String>('moderation-note')))
        .controller!
        .text;
  }

  testWidgets('a note that failed after leaving the page comes back, said',
      (tester) async {
    final service = await leaveWhileSending(tester);
    service.appealHold!.complete(ModerationActionOutcome.failed);
    await tester.pumpAndSettle();

    expect(await openNote(tester), 'My side.');
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
        find.ancestor(
            of: find.text(en.commonActionFailedToast),
            matching: find.byType(CreatorProblem)),
        findsOneWidget);
  });

  testWidgets('a note that failed after leaving does not reach another account',
      (tester) async {
    final service = await leaveWhileSending(tester);
    AccountIdentity.notifyListenersChanged();
    service.appealHold!.complete(ModerationActionOutcome.failed);
    await tester.pumpAndSettle();

    expect(await openNote(tester), isEmpty);
  });
}
