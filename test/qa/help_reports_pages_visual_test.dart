// Pictures of the Help, Reports, closure and export surfaces. Writes frames
// only when KUBUS_VISUAL_OUT names a folder.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/account_closure.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/account_closure_status_screen.dart';
import 'package:art_kubus/screens/moderation/my_reports_screen.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/services/account_data_export_service.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/content_report_service.dart';
import 'package:art_kubus/widgets/account_data_export_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

const _token = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

class _ReceiptStore extends AuthCredentialStore {
  _ReceiptStore() : super(web: true);
  String? receipt;
  @override
  Future<void> saveClosureReceipt(String value) async => receipt = value;
  @override
  Future<String?> readClosureReceipt() async => receipt;
  @override
  Future<void> clearClosureReceipt() async => receipt = null;
}

class _Reports extends ContentReportService {
  _Reports(this.mode);
  final String mode;

  @override
  Future<ModerationActionOutcome> appeal(String reportId,
          {required String note}) async =>
      mode == 'limited'
          ? ModerationActionOutcome.tooManyRequests
          : ModerationActionOutcome.failed;

  @override
  Future<ModerationLoadResult> load() async {
    switch (mode) {
      case 'loading':
        return Completer<ModerationLoadResult>().future;
      case 'failed':
        return const ModerationLoadResult.failed(
            ModerationActionOutcome.failed);
      case 'signedout':
        return const ModerationLoadResult.failed(
            ModerationActionOutcome.signInRequired);
      case 'empty':
        return const ModerationLoadResult.loaded(ModerationOverview());
    }
    DecisionAboutMe decision(String id,
            {String? state, String? reinstatement, bool appealed = false}) =>
        DecisionAboutMe(
          id: id,
          targetType: 'post',
          outcome: 'content_restricted',
          statementOfReasons:
              'The picture shows a private person who did not agree to be shown. '
              'The rest of the post stays where it was.',
          decidedAt: DateTime(2026, id == 'a' ? 12 : 11, id == 'a' ? 8 : 28),
          appealRequested: appealed,
          appealResult: null,
          appealResultReason: null,
          contentState: state,
          reinstatement: reinstatement,
        );
    return ModerationLoadResult.loaded(ModerationOverview(decisions: [
      decision('a', state: 'restricted'),
      decision('b',
          state: 'restricted', reinstatement: 'under_review', appealed: true),
    ], reports: [
      ReporterReport(
        id: 'r',
        targetType: 'post',
        reasonCode: 'spam',
        status: 'resolved',
        outcome: 'content_removed',
        outcomeReason: 'Removed after review.',
        decidedAt: DateTime(2026, 10, 3),
        reconsiderationRequested: false,
        createdAt: DateTime(2026, 10, 1),
      ),
      ReporterReport(
        id: 's',
        targetType: 'post',
        reasonCode: 'spam',
        status: 'open',
        outcome: null,
        outcomeReason: null,
        decidedAt: null,
        reconsiderationRequested: false,
        createdAt: DateTime(2026, 12, 20),
      ),
    ]));
  }
}

Map<String, Object?> _ticket(String id, String subject, String status,
        [bool messages = false]) =>
    {
      'id': id,
      'subject': subject,
      'kind': id == 't2' ? 'bug' : 'support',
      'status': status,
      'created_at': '2026-12-08T09:00:00.000Z',
      'updated_at': '2026-12-12T10:00:00.000Z',
      if (messages)
        'messages': [
          {
            'sender_type': 'user',
            'message': 'The map stays blank after I sign in on my phone.',
            'created_at': '2026-12-08T09:00:00.000Z',
          },
          {
            'sender_type': 'admin',
            'message': 'Thank you. Which phone is it, and does it happen on '
                'Wi-Fi too?',
            'created_at': '2026-12-09T09:00:00.000Z',
          },
        ],
    };

/// A send that waits for the case to answer it, and reads that stop working.
Completer<http.Response>? _laterPost;
bool _readsFail = false;
bool _holdRead = false;
Completer<http.Response>? _heldRead;

typedef _Act = Future<void> Function(WidgetTester tester, bool sl);

class _Case {
  const _Case(this.name, this.build,
      {this.act,
      this.signedIn = true,
      this.enabled = true,
      this.failRead = false,
      this.holdPost = false,
      this.laterPost = false,
      this.postStatus,
      this.postError = 'x',
      this.receipt,
      this.tall = false});
  final String name;
  final Widget Function() build;
  final _Act? act;
  final bool signedIn, enabled, failRead, holdPost, tall, laterPost;

  /// What a send is answered with at once.
  final int? postStatus;

  /// What the server says with it.
  final String postError;

  /// The closure state the server answers; null keeps no receipt.
  final String? receipt;
}

Widget _help([SupportSection section = SupportSection.faq]) =>
    SupportCenterScreen(initialSection: section);

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _wait(tester);
  await tester.tap(finder);
  await _wait(tester);
}

Future<void> _openTicket(WidgetTester tester, String subject) =>
    _press(tester, find.text(subject));

Future<void> _type(WidgetTester tester, String id, String text) async {
  await tester.enterText(
      find.descendant(
          of: find.byKey(ValueKey<String>('support_field_$id')),
          matching: find.byType(TextFormField)),
      text);
  await tester.pump();
}

final _cases = <_Case>[
  _Case('help', _help),
  // The stair once the requests have been read: the count under its word.
  _Case('help-waiting', _help, act: (t, sl) async {
    await _press(
        t, find.byKey(const ValueKey<String>('cube:support-requests')));
    final back = find.byKey(const ValueKey<String>('cube:support-faq'));
    if (back.evaluate().isNotEmpty) {
      await _press(t, back);
    } else {
      await t.binding.handlePopRoute();
      await _wait(t);
    }
    // The picture is of the page's top, not of where the press scrolled.
    t
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!
        .jumpTo(0);
    await _wait(t);
  }),
  _Case('help-answer', _help,
      act: (t, sl) =>
          _press(t, find.byKey(const ValueKey<String>('support_faq_3')))),
  _Case('help-write', () => _help(SupportSection.contact)),
  _Case('help-write-errors', () => _help(SupportSection.contact),
      act: (t, sl) async {
    await _press(t, find.text(sl ? 'Pošlji zahtevek' : 'Send request'));
  }),
  _Case('help-write-sending', () => _help(SupportSection.contact),
      holdPost: true, act: (t, sl) async {
    await _type(t, 'subject', 'Map does not load');
    await _type(t, 'message', 'The map stays blank after sign-in.');
    await _press(t, find.text(sl ? 'Pošlji zahtevek' : 'Send request'));
  }),
  _Case('help-fix', () => _help(SupportSection.bug)),
  _Case('help-fix-details', () => _help(SupportSection.bug), tall: true,
      act: (t, sl) async {
    await _press(t, find.text(sl ? 'Dodaj podrobnosti' : 'Add details'));
  }),
  _Case('help-replies', () => _help(SupportSection.requests)),
  _Case('help-replies-empty', () => _help(SupportSection.requests),
      act: null, signedIn: true),
  _Case('help-replies-failed', () => _help(SupportSection.requests),
      failRead: true),
  _Case('help-replies-signed-out', () => _help(SupportSection.requests),
      signedIn: false),
  _Case('help-unavailable', () => _help(SupportSection.contact),
      enabled: false),
  _Case('help-conversation', () => _help(SupportSection.requests),
      tall: true, act: (t, sl) => _openTicket(t, 'Map does not load')),
  _Case('help-conversation-closed', () => _help(SupportSection.requests),
      tall: true, act: (t, sl) => _openTicket(t, 'A question about my event')),
  _Case('reports', () => MyReportsScreen(service: _Reports('full')),
      tall: true),
  _Case('reports-loading', () => MyReportsScreen(service: _Reports('loading'))),
  _Case('reports-empty', () => MyReportsScreen(service: _Reports('empty'))),
  _Case('reports-failed', () => MyReportsScreen(service: _Reports('failed'))),
  _Case('reports-signed-out',
      () => MyReportsScreen(service: _Reports('signedout'))),
  _Case('reports-note', () => MyReportsScreen(service: _Reports('full')),
      act: (t, sl) =>
          _press(t, find.byKey(const ValueKey<String>('appeal-a')))),
  // A note that could not be sent is still in the reopened sheet.
  _Case('reports-note-kept', () => MyReportsScreen(service: _Reports('full')),
      act: (t, sl) async {
    final appeal = find.byKey(const ValueKey<String>('appeal-a'));
    await _press(t, appeal);
    await t.enterText(find.byKey(const ValueKey<String>('moderation-note')),
        'The person in the picture is me.');
    await t.pump();
    await _press(t, find.byKey(const ValueKey<String>('moderation-note-send')));
    // Past the failure sentence.
    await t.pump(const Duration(seconds: 4));
    await _wait(t);
    await _press(t, appeal);
  }),
  // The states of review 5 and R68: said above the button.
  _Case('r5-fix-invalid', () => _help(SupportSection.bug), act: (t, sl) async {
    await _press(
        t, find.text(sl ? 'Pošlji prijavo napake' : 'Send bug report'));
  }),
  _Case('r5-write-invalid', () => _help(SupportSection.contact),
      act: (t, sl) async {
    await _press(t, find.text(sl ? 'Pošlji zahtevek' : 'Send request'));
  }),
  for (final (name, status) in [
    ('r5-reply-failed', 500),
    ('r5-reply-reloading', 200),
  ])
    _Case(name, () => _help(SupportSection.requests),
        tall: true,
        postStatus: status == 200 ? null : status, act: (t, sl) async {
      await _openTicket(t, 'Map does not load');
      await t.enterText(
          find.descendant(
              of: find.byKey(const ValueKey<String>('support_field_reply')),
              matching: find.byType(TextField)),
          'It is an older Android phone.');
      await t.pump();
      _holdRead = status == 200;
      _readsFail = status == 200;
      await _press(t, find.text(sl ? 'Pošlji odgovor' : 'Send reply'));
    }),
  // The reopened sheet says why the note did not go.
  _Case('r5-note-said', () => MyReportsScreen(service: _Reports('limited')),
      act: (t, sl) async {
    final appeal = find.byKey(const ValueKey<String>('appeal-a'));
    await _press(t, appeal);
    await t.enterText(find.byKey(const ValueKey<String>('moderation-note')),
        'The person in the picture is me.');
    await t.pump();
    await _press(t, find.byKey(const ValueKey<String>('moderation-note-send')));
    await t.pump(const Duration(seconds: 4));
    await _wait(t);
    await _press(t, appeal);
  }),
  // The states of review 4.
  _Case('r4-write-failed', () => _help(SupportSection.contact), postStatus: 500,
      act: (t, sl) async {
    await _type(t, 'subject', 'Map does not load');
    await _type(t, 'message', 'The map stays blank after sign-in.');
    await _press(t, find.text(sl ? 'Pošlji zahtevek' : 'Send request'));
  }),
  _Case('r4-replies-sent', () => _help(SupportSection.contact), laterPost: true,
      act: (t, sl) async {
    await _type(t, 'subject', 'Map does not load');
    await _type(t, 'message', 'The map stays blank after sign-in.');
    await _press(t, find.text(sl ? 'Pošlji zahtevek' : 'Send request'));
    final cube = find.byKey(const ValueKey<String>('cube:support-requests'));
    final phone = cube.evaluate().isEmpty;
    if (phone) {
      await t.binding.handlePopRoute();
      await _wait(t);
    } else {
      await _press(t, cube);
    }
    _laterPost!.complete(http.Response('{"success":true,"data":{}}', 200,
        headers: {'content-type': 'application/json'}));
    await _wait(t);
    // Past the toast.
    await t.pump(const Duration(seconds: 5));
    await _wait(t);
    if (phone) await _press(t, cube);
  }),
  _Case('r4-conversation-unread', () => _help(SupportSection.requests),
      tall: true, act: (t, sl) async {
    await _openTicket(t, 'Map does not load');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey<String>('support_field_reply')),
            matching: find.byType(TextField)),
        'It is an older Android phone.');
    await t.pump();
    _readsFail = true;
    await _press(t, find.text(sl ? 'Pošlji odgovor' : 'Send reply'));
  }),
  _Case('r4-note-limited', () => MyReportsScreen(service: _Reports('limited')),
      act: (t, sl) async {
    await _press(t, find.byKey(const ValueKey<String>('appeal-a')));
    await t.enterText(find.byKey(const ValueKey<String>('moderation-note')),
        'The person in the picture is me.');
    await t.pump();
    await _press(t, find.byKey(const ValueKey<String>('moderation-note-send')));
  }),
  // A refusal by the server, without and with a field it names.
  for (final (name, error) in [
    ('r6-write-refused', 'kind must be support or bug'),
    ('r6-write-refused-field', 'subject must be 255 characters or fewer'),
  ])
    _Case(name, () => _help(SupportSection.contact),
        postStatus: 400, postError: error, act: (t, sl) async {
      await _type(t, 'subject', 'Map does not load');
      await _type(t, 'message', 'The map stays blank after sign-in.');
      await _press(t, find.text(sl ? 'Pošlji zahtevek' : 'Send request'));
    }),
  _Case('r6-reply-refused-field', () => _help(SupportSection.requests),
      tall: true,
      postStatus: 400,
      postError: 'message is required', act: (t, sl) async {
    await _openTicket(t, 'Map does not load');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey<String>('support_field_reply')),
            matching: find.byType(TextField)),
        'It is an older Android phone.');
    await t.pump();
    await _press(t, find.text(sl ? 'Pošlji odgovor' : 'Send reply'));
  }),
  // A pasted receipt that is not taken, with and without a stored one.
  for (final (name, stored) in [
    ('r6-closure-refused', null),
    ('r6-closure-refused-stored', 'processing'),
  ])
    _Case(name, () => const AccountClosureStatusScreen(),
        signedIn: false, receipt: stored, tall: true, act: (t, sl) async {
      await t.enterText(find.byType(TextField), 'not a receipt');
      await t.pump();
      await _press(
          t, find.text(sl ? 'Preveri to potrdilo' : 'Check this receipt'));
    }),
  _Case('closure', () => const AccountClosureStatusScreen(),
      signedIn: false, receipt: 'review_required', tall: true),
  _Case('closure-no-receipt', () => const AccountClosureStatusScreen()),
  _Case('closure-failed', () => const AccountClosureStatusScreen(),
      signedIn: false, receipt: 'x', failRead: true),
  for (final (name, outcome) in [
    ('export', null),
    ('export-failed', AccountDataExportOutcome.failed),
  ])
    _Case(
        name,
        () => Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showAccountDataExportDialog(context,
                        service: AccountDataExportService(
                            fetch: () async => throw StateError('synthetic'))),
                    child: const Text('open'),
                  ),
                ),
              ),
            ), act: (t, sl) async {
      await _press(t, find.text('open'));
      if (outcome != null) {
        await _press(t,
            find.text(sl ? 'Prenesi' : 'Download', skipOffstage: false).last);
      }
    }),
];

void main() {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) {
    test('help and reports pictures', () {},
        skip: 'Set KUBUS_VISUAL_OUT to a folder to render.');
    return;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    await QaFontLoader.ensureLoaded();
  });

  const variants = <(String, Size, Brightness, String, double)>[
    ('390', Size(390, 844), Brightness.light, 'en', 1),
    ('390-dark', Size(390, 844), Brightness.dark, 'en', 1),
    ('1440', Size(1440, 900), Brightness.light, 'en', 1),
    ('320-x2-sl', Size(320, 720), Brightness.light, 'sl', 2),
  ];

  for (final entry in _cases) {
    for (final (tag, base, brightness, locale, scale) in [
      if (entry.name.startsWith(RegExp('r[456]-'))) ...[
        ('320-x2-sl', const Size(320, 720), Brightness.light, 'sl', 2.0),
        ('390', const Size(390, 844), Brightness.light, 'en', 1.0),
        ('390-dark-sl', const Size(390, 844), Brightness.dark, 'sl', 1.0),
        ('1440', const Size(1440, 900), Brightness.light, 'en', 1.0),
      ] else
        ...variants,
      if (entry.name == 'help-waiting') ...[
        ('360', const Size(360, 780), Brightness.light, 'en', 1.0),
        ('360-sl', const Size(360, 780), Brightness.light, 'sl', 1.0),
        ('390-sl', const Size(390, 844), Brightness.light, 'sl', 1.0),
        ('360-x2-sl', const Size(360, 780), Brightness.light, 'sl', 2.0),
        ('390-x2', const Size(390, 844), Brightness.light, 'en', 2.0),
      ],
      if (entry.name == 'help' || entry.name == 'reports') ...[
        ('1100-sl', const Size(1100, 800), Brightness.light, 'sl', 1.0),
        ('900-sl', const Size(900, 800), Brightness.light, 'sl', 1.0),
      ],
    ]) {
      final size = base.width == 320
          ? const Size(320, 1900)
          : entry.tall && base.width < 500
              ? Size(base.width, 1400)
              : base;
      testWidgets('${entry.name}-$tag', (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        FlutterSecureStorage.setMockInitialValues(<String, String>{});
        final api = BackendApiService();
        api.resetCredentialStoreForTesting(store: _ReceiptStore());
        api.setAuthTokenForTesting(entry.signedIn ? _token : null);
        BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
        if (entry.receipt != null) {
          await api.saveAccountClosureReceipt(AccountClosureReceipt(
              operationId: '00000000-0000-4000-8000-000000000001',
              statusToken: 'a' * 64,
              accountId: 'synthetic-user'));
        }
        final empty = entry.name == 'help-replies-empty';
        _laterPost = Completer<http.Response>();
        _readsFail = false;
        _holdRead = false;
        _heldRead = Completer<http.Response>();
        MyReportsScreen.forgetUnsentNotes();
        api.setHttpClient(MockClient((request) async {
          if (request.method == 'POST' && entry.holdPost) {
            return Completer<http.Response>().future;
          }
          if (entry.failRead) return http.Response('{"error":"x"}', 500);
          final path = request.url.path;
          if (request.method == 'POST' && path.contains('/support/')) {
            if (entry.laterPost) return _laterPost!.future;
            final status = entry.postStatus;
            if (status != null) {
              return http.Response(
                  jsonEncode({'error': entry.postError}), status);
            }
          }
          // The reply is taken; reading the request again is not answered.
          if (_readsFail && request.method == 'POST') {
            return http.Response(
                jsonEncode({
                  'success': true,
                  'data': _ticket('t1', 'Map does not load', 'open', true),
                }),
                200,
                headers: {'content-type': 'application/json'});
          }
          if (_holdRead && path.endsWith('/t1')) {
            return _heldRead!.future;
          }
          if (_readsFail && path.endsWith('/t1')) {
            return http.Response('{"error":"x"}', 500);
          }
          Object? data = <Object?>[
            if (!empty) ...[
              _ticket('t1', 'Map does not load', 'pending'),
              _ticket('t2', 'The camera stays dark in AR', 'open'),
              _ticket('t3', 'A question about my event', 'closed'),
            ],
          ];
          if (path.endsWith('/t1')) {
            data = _ticket('t1', 'Map does not load', 'pending', true);
          } else if (path.endsWith('/t3')) {
            data = _ticket('t3', 'A question about my event', 'closed', true);
          } else if (path.endsWith('/account-closure/status')) {
            data = {'state': entry.receipt, 'lawfulRetention': true};
          }
          return http.Response(jsonEncode({'success': true, 'data': data}), 200,
              headers: {'content-type': 'application/json'});
        }));
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final handler = FlutterError.onError;
        final errors = await pumpProductSurface(
          tester,
          size: size,
          locale: Locale(locale),
          brightness: brightness,
          textScale: scale,
          extraProviders: [
            ChangeNotifierProvider<SupportCenterProvider>(
              create: (_) =>
                  SupportCenterProvider(supportEnabled: entry.enabled),
            ),
          ],
          child: entry.build(),
        );
        await _wait(tester);
        try {
          await entry.act?.call(tester, locale == 'sl');
        } catch (error) {
          errors.add('act: ${'$error'.split('\n').first}');
        }
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await _wait(tester);
        FlutterError.onError = handler;
        await tester.runAsync(() async {
          // The whole view, so dialogs and sheets are in the picture.
          // ignore: invalid_use_of_protected_member
          final layer = tester.binding.renderViews.single.layer! as OffsetLayer;
          final image = await layer.toImage(Offset.zero & size);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/${entry.name}-$tag.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
        // A read still held is answered while its provider is alive.
        if (_holdRead) {
          _heldRead!.complete(http.Response('{"error":"x"}', 500));
          await _wait(tester);
        }
        await tester.pumpWidget(const SizedBox());
        // Past every request timeout.
        await tester.pump(const Duration(seconds: 120));
        expect(errors, isEmpty);
      });
    }
  }
}
