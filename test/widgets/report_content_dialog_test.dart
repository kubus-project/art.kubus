import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/content_report_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/legal_document_link_action.dart';
import 'package:art_kubus/widgets/report_content_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/qa_font_loader.dart';

ContentReportDraft? _result;
bool _closed = false;

Future<void> _open(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  bool signedIn = true,
  Future<void> Function(ContentReportDraft)? onSubmit,
  bool realSend = false,
  Size size = const Size(900, 1800),
  ThemeData? theme,
}) async {
  _result = null;
  _closed = false;
  AccountSessionFixture.end();
  if (signedIn) {
    AccountSessionFixture.start(accountId: 'report-dialog-account');
  }
  addTearDown(AccountSessionFixture.end);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              await showReportContentDialog(
                context,
                targetType: 'artwork',
                targetId: 'artwork-1',
                subject: 'Subject',
                onSubmit: realSend
                    ? null
                    : onSubmit ??
                        (draft) async {
                          _result = draft;
                        },
              );
              _closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder _submit() => find.byKey(const ValueKey<String>('report-submit'));
bool _submitEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_submit()).onPressed != null;

Future<void> _pick(WidgetTester tester, ReportCategory category) async {
  final tile = find.byKey(Key('choice_${category.index}'));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() async {
    AccountSessionFixture.end();
    await pumpEventQueue();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('the reasons stand in frames that begin on the edge',
      (tester) async {
    await _open(tester);
    final l10n = lookupAppLocalizations(const Locale('en'));
    Border frame(int i) => (tester
            .widget<Container>(find.descendant(
                of: find.byKey(Key('choice_$i')),
                matching: find.byType(Container)))
            .decoration! as BoxDecoration)
        .border! as Border;
    // Before a choice every frame can be seen, and the first begins under the
    // question.
    for (var i = 0; i < ReportCategory.values.length; i++) {
      expect(frame(i).top.color.a, 1, reason: 'reason $i');
    }
    expect(tester.getTopLeft(find.byKey(const Key('choice_0'))).dx,
        tester.getTopLeft(find.text(l10n.reportContentCategoryLabel)).dx);
    // The frames of the others stay when one is chosen.
    await tester.tap(find.byKey(const Key('choice_4')));
    await tester.pumpAndSettle();
    expect(frame(0).top.color.a, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('send is disabled until a category is chosen', (tester) async {
    await _open(tester);
    expect(_submitEnabled(tester), isFalse);
    await _pick(tester, ReportCategory.spam);
    expect(_submitEnabled(tester), isTrue);
  });

  testWidgets('the details counter ends on the field edge', (tester) async {
    await _open(tester, theme: ThemeProvider().lightTheme);
    final details = find.byKey(const ValueKey<String>('report-details'));
    final counter = find.text('0/5000');
    expect(tester.getRect(counter).right,
        closeTo(tester.getRect(details).right, 1));
  });

  testWidgets(
      'choosing a reason brings its details field into view on a 390 by 700 phone',
      (tester) async {
    await _open(tester, size: const Size(390, 700));
    await _pick(tester, ReportCategory.copyright);

    final dialog = find.byType(KubusAlertDialog);
    final viewport = find.descendant(
      of: dialog,
      matching: find.byType(SingleChildScrollView),
    );
    final details = find.byKey(const ValueKey<String>('report-details'));
    final viewportRect = tester.getRect(viewport.first);
    final detailsRect = tester.getRect(details);
    expect(detailsRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(detailsRect.bottom, lessThanOrEqualTo(viewportRect.bottom));
    expect(details.hitTestable(), findsOneWidget);
  });

  testWidgets(
      'on a small phone the buttons and a failed answer stay in view, also '
      'with the keyboard open', (tester) async {
    await _open(tester,
        size: const Size(360, 640),
        onSubmit: (_) async => throw Exception('no line'));
    bool inView(Finder finder) =>
        finder.hitTestable().evaluate().isNotEmpty &&
        tester.getRect(finder).bottom <= 640;
    expect(inView(_submit()), isTrue);
    expect(inView(find.text('Cancel')), isTrue);

    // Typing keeps its field although the keyboard takes half of the screen.
    final details = find.byKey(const ValueKey<String>('report-details'));
    await _pick(tester, ReportCategory.spam);
    await tester.ensureVisible(details);
    await tester.tap(details);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.enterText(details, 'The same text three times.');
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_submit()).bottom, lessThanOrEqualTo(360));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.text('The same text three times.'), findsOneWidget);

    // The answer to a press comes to where the button is.
    await tester.ensureVisible(find.text('Subject'));
    await tester.tap(_submit());
    await tester.pumpAndSettle();
    expect(
        inView(find.byKey(const ValueKey<String>('report-not-sent'))), isTrue);
  });

  testWidgets('an ordinary category sends without a statement', (tester) async {
    await _open(tester);
    await _pick(tester, ReportCategory.harassment);
    expect(
        find.byKey(const ValueKey<String>('report-good-faith')), findsNothing);
    await tester.tap(_submit());
    await tester.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_result!.category, ReportCategory.harassment);
    expect(_result!.goodFaithStatement, isFalse);
  });

  testWidgets('copyright needs the good-faith statement and an explanation',
      (tester) async {
    await _open(tester);
    await _pick(tester, ReportCategory.copyright);
    expect(find.byKey(const ValueKey<String>('report-good-faith')),
        findsOneWidget);
    expect(_submitEnabled(tester), isFalse);

    await tester.enterText(find.byKey(const ValueKey<String>('report-details')),
        'This photograph is mine.');
    await tester.pump();
    expect(_submitEnabled(tester), isFalse, reason: 'statement still missing');

    final box = find.byKey(const ValueKey<String>('report-good-faith'));
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect(_submitEnabled(tester), isTrue);

    await tester.tap(_submit());
    await tester.pumpAndSettle();
    expect(_result!.category, ReportCategory.copyright);
    expect(_result!.goodFaithStatement, isTrue);
    expect(_result!.details, 'This photograph is mine.');
  });

  testWidgets('switching away from a notice category drops the statement',
      (tester) async {
    await _open(tester);
    await _pick(tester, ReportCategory.illegalContent);
    final box = find.byKey(const ValueKey<String>('report-good-faith'));
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pumpAndSettle();
    await _pick(tester, ReportCategory.spam);
    await tester.tap(_submit());
    await tester.pumpAndSettle();
    expect(_result!.category, ReportCategory.spam);
    expect(_result!.goodFaithStatement, isFalse);
  });

  testWidgets('an invalid contact address blocks sending and is explained',
      (tester) async {
    await _open(tester);
    await _pick(tester, ReportCategory.spam);
    final email = find.byKey(const ValueKey<String>('report-contact-email'));
    await tester.ensureVisible(email);
    final words = find.descendant(
        of: find.byType(TextField), matching: find.byType(EditableText));
    expect(words, findsNWidgets(2));
    expect(tester.getTopLeft(words.first).dx, tester.getTopLeft(words.last).dx,
        reason: 'both fields start on one line');
    await tester.enterText(email, 'not-an-address');
    await tester.pump();
    expect(_submitEnabled(tester), isFalse);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await tester.enterText(email, 'me@example.test');
    await tester.pump();
    expect(_submitEnabled(tester), isTrue);
  });

  testWidgets('cancel returns nothing', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_result, isNull);
  });

  testWidgets('a failed send keeps the same report form and lets it retry',
      (tester) async {
    final firstAnswer = Completer<void>();
    var attempts = 0;
    ContentReportDraft? attemptedDraft;
    await _open(
      tester,
      locale: const Locale('sl'),
      onSubmit: (draft) async {
        attempts++;
        attemptedDraft = draft;
        if (attempts == 1) await firstAnswer.future;
      },
    );
    await _pick(tester, ReportCategory.copyright);
    final details = find.byKey(const ValueKey<String>('report-details'));
    await tester.ensureVisible(details);
    await tester.enterText(details, 'Ta fotografija je moja.');
    await tester.pump();
    final goodFaith = find.byKey(const ValueKey<String>('report-good-faith'));
    await tester.ensureVisible(goodFaith);
    await tester.tap(goodFaith);
    await tester.pumpAndSettle();

    await tester.ensureVisible(_submit());
    await tester.tap(_submit());
    await tester.pump();
    expect(attempts, 1);
    // Neither a tap outside, Back nor Cancel loses the words while they are sent.
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    final cancel = find.widgetWithText(TextButton,
        AppLocalizations.of(tester.element(_submit()))!.commonCancel);
    expect(tester.widget<TextButton>(cancel).onPressed, isNull);
    expect(find.byType(KubusAlertDialog), findsOneWidget);
    expect(find.text('Prijava ni bila poslana. Poskusi znova.'), findsNothing);

    firstAnswer.completeError(StateError('server refused report'));
    await tester.pump();
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(_submit()))!;
    expect(find.text(l10n.reportContentNotSent), findsOneWidget);
    expect(_closed, isFalse);
    expect(
      tester
          .widget<RadioGroup<ReportCategory?>>(
              find.byType(RadioGroup<ReportCategory?>))
          .groupValue,
      ReportCategory.copyright,
    );
    expect(tester.widget<TextField>(details).controller!.text,
        'Ta fotografija je moja.');
    expect(tester.widget<KubusCheckRow>(goodFaith).value, isTrue);

    await tester.ensureVisible(_submit());
    await tester.tap(_submit());
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(_closed, isTrue);
    expect(attemptedDraft?.category, ReportCategory.copyright);
    expect(attemptedDraft?.details, 'Ta fotografija je moja.');
    expect(attemptedDraft?.goodFaithStatement, isTrue);
  });

  testWidgets('the form sends the target type and id it was opened with',
      (tester) async {
    final sent = <Map<String, dynamic>>[];
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setHttpClient(MockClient((request) async {
        if (request.url.path == '/api/reports') {
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response('{"success":true,"data":{}}', 201,
            headers: const {'content-type': 'application/json'});
      }));
    addTearDown(
        () => BackendApiService().setHttpClient(createPlatformHttpClient()));
    await _open(tester, realSend: true);
    await _pick(tester, ReportCategory.spam);

    await tester.ensureVisible(_submit());
    await tester.tap(_submit());
    await tester.pumpAndSettle();

    expect(sent.single, <String, dynamic>{
      'targetType': 'artwork',
      'targetId': 'artwork-1',
      'reason': 'spam',
      'reasonCode': 'spam',
    });
    expect(_closed, isTrue);
  });

  testWidgets('a guest sees the account question before the report form',
      (tester) async {
    await _open(tester, signedIn: false);

    expect(find.text('Not now'), findsOneWidget);
    expect(_submit(), findsNothing);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(_submit(), findsNothing);
    expect(_closed, isTrue);
  });

  testWidgets('rights-type categories explain how the notice is handled',
      (tester) async {
    await _open(tester);
    final note = find.byKey(const ValueKey<String>('report-rights-note'));
    expect(note, findsNothing);
    await _pick(tester, ReportCategory.spam);
    expect(note, findsNothing);
    for (final category in [
      ReportCategory.copyright,
      ReportCategory.illegalContent,
      ReportCategory.privacy,
    ]) {
      await _pick(tester, category);
      expect(note, findsOneWidget, reason: category.wire);
    }
    final text = tester.widget<Text>(note).data!;
    expect(text, contains('support@kubus.site'));
    expect(text, contains('no legal action'));
    await _pick(tester, ReportCategory.harassment);
    expect(note, findsNothing);
  });

  testWidgets('the rights note is shown in Slovenian', (tester) async {
    await _open(tester, locale: const Locale('sl'));
    await _pick(tester, ReportCategory.copyright);
    final note = find.byKey(const ValueKey<String>('report-rights-note'));
    expect(note, findsOneWidget);
    expect(tester.widget<Text>(note).data, contains('brezplačna'));
  });

  testWidgets('the rights note links to the takedown section of the Terms',
      (tester) async {
    await _open(tester);
    expect(find.byType(LegalDocumentLinkAction), findsNothing);
    await _pick(tester, ReportCategory.copyright);
    final link = tester
        .widget<LegalDocumentLinkAction>(find.byType(LegalDocumentLinkAction));
    expect(link.document, LegalDocument.takedownNotice);
    await _pick(tester, ReportCategory.spam);
    expect(find.byType(LegalDocumentLinkAction), findsNothing);
  });

  testWidgets('Slovenian shows every label in Slovenian', (tester) async {
    await _open(tester, locale: const Locale('sl'));
    expect(find.text('Prijavi vsebino'), findsOneWidget);
    expect(find.text('Nezakonita vsebina'), findsOneWidget);
    expect(find.text('Avtorske ali druge pravice'), findsOneWidget);
    expect(find.text('Pošlji prijavo'), findsOneWidget);
    await _pick(tester, ReportCategory.copyright);
    expect(find.textContaining('V dobri veri izjavljam'), findsOneWidget);
  });
}
