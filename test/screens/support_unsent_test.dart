// What is typed on the Help page and not sent stays with its request and its
// account, and what was sent never comes back.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/widgets/common/settings_check.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/signed_in_profile.dart';
import '../support/support_page_fixture.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

const _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

http.Response _answer(Object? data, [int status = 200]) =>
    http.Response(jsonEncode({'success': status == 200, 'data': data}), status,
        headers: {'content-type': 'application/json'});

Map<String, Object?> _ticket(String id) => <String, Object?>{
      'id': id,
      'subject': 'Request $id',
      'status': 'open',
      'kind': 'support',
      'messages': <Object?>[],
    };

/// The server of these tests; a send waits for [send].
late Completer<http.Response> send;
late SupportCenterProvider support;

late ProfileProvider profile;

/// Reading one request fails while this is true.
var failReads = false;
final posts = <String>[];

/// Reading one request waits while this is set.
Completer<void>? holdRead;

/// The part Help opens on.
var openOn = SupportSection.faq;

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  send = Completer<http.Response>();
  support = SupportCenterProvider(supportEnabled: true);
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.method == 'POST') {
      if (request.url.path.contains('/support/')) posts.add(request.url.path);
      return send.future;
    }
    final path = request.url.path;
    if (failReads && (path.endsWith('/A') || path.endsWith('/B'))) {
      return _answer(null, 500);
    }
    if (path.endsWith('/A') || path.endsWith('/B')) await holdRead?.future;
    if (path.endsWith('/A')) return _answer(_ticket('A'));
    if (path.endsWith('/B')) return _answer(_ticket('B'));
    return _answer(<Object?>[_ticket('A'), _ticket('B')]);
  }));
  profile = signedInProfile(accountId: 'account-a');
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<SupportCenterProvider>.value(value: support),
      ...islandProviders(profile: profile),
    ],
    child: MaterialApp(
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routes: <String, WidgetBuilder>{
        // As the app does it: signing in builds a new Help page and then
        // removes the old one.
        '/sign-in': (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  final sent = ModalRoute.of(context)!.settings.arguments!
                      as Map<String, Object?>;
                  Navigator.of(context).pushNamedAndRemoveUntil(
                    '/support',
                    (route) => route.isFirst,
                    arguments: sent['redirectArguments'],
                  );
                },
                child: const Text('sign in here'),
              ),
            ),
        '/support': (context) {
          final args = ModalRoute.of(context)!.settings.arguments!
              as Map<String, String>;
          return SupportCenterScreen(
            initialSection: SupportSection.values.byName(args['section']!),
            resumeInterrupted: true,
            resumeTicketId: args['ticketId'],
          );
        },
      },
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SupportCenterScreen(initialSection: openOn))),
          child: const Text('open help'),
        ),
      ),
    ),
  ));
  await _press(tester, find.text('open help'));
}

Future<void> _part(WidgetTester tester, SupportSection section) => _press(
    tester, find.byKey(ValueKey<String>('cube:support-${section.name}')));

Future<void> _leave(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(SupportCenterScreen))).pop();
  await _settle(tester);
  expect(find.byType(SupportCenterScreen), findsNothing);
}

Future<void> _request(WidgetTester tester, String id) =>
    _press(tester, find.text('Request $id'));

Future<void> _backToList(WidgetTester tester) =>
    _press(tester, find.byTooltip('Back'));

Finder _reply() => supportField('Reply', type: TextField);

String _replyText(WidgetTester tester) =>
    tester.widget<TextField>(_reply()).controller!.text;

String _text(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(supportField(label)).controller!.text;

Future<void> _sendRequest(WidgetTester tester) async {
  await _part(tester, SupportSection.contact);
  await tester.enterText(supportField('Subject'), 'Once');
  await tester.enterText(supportField('Message'), 'Only once');
  await _press(tester, find.text('Send request'));
}

Future<void> _sendReply(WidgetTester tester) async {
  await _part(tester, SupportSection.requests);
  await _request(tester, 'A');
  await tester.enterText(_reply(), 'for A');
  await _press(tester, find.text('Send reply'));
}

/// B holds unsent text, A's reply is on its way, and B is open again.
Future<void> _sendReplyWithUnsentB(WidgetTester tester) async {
  await _part(tester, SupportSection.requests);
  await _request(tester, 'B');
  await tester.enterText(_reply(), 'for B');
  await _backToList(tester);
  await _request(tester, 'A');
  await tester.enterText(_reply(), 'for A');
  await _press(tester, find.text('Send reply'));
  await _backToList(tester);
  await _request(tester, 'B');
  expect(_replyText(tester), 'for B');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async => null);
    BackendApiService().resetCredentialStoreForTesting();
    openOn = SupportSection.faq;
    failReads = false;
    posts.clear();
    holdRead = null;
  });
  tearDown(AccountSessionFixture.end);

  testWidgets('a request sent while leaving does not come back',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    send.complete(_answer(_ticket('N')));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    expect(_text(tester, 'Subject'), isEmpty);
    expect(_text(tester, 'Message'), isEmpty);
  });

  testWidgets('a request that fails after leaving comes back', (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    send.complete(_answer(null, 500));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    expect(_text(tester, 'Subject'), 'Once');
    expect(_text(tester, 'Message'), 'Only once');
  });

  testWidgets('a reply sent while leaving does not come back', (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await _backToList(tester);
    await _leave(tester);
    send.complete(_answer(_ticket('A')));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), isEmpty);
  });

  testWidgets('a reply that fails after leaving comes back', (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await _leave(tester);
    send.complete(_answer(null, 500));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), 'for A');
    // Said now, the first time it can be seen.
    expect(
        find.text(
            lookupAppLocalizations(const Locale('en')).supportErrorGeneric),
        findsOneWidget);
    await _leave(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(
        find.text(
            lookupAppLocalizations(const Locale('en')).supportErrorGeneric),
        findsNothing);
    expect(_replyText(tester), 'for A');
  });

  testWidgets('every unsent reply survives leaving', (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    await tester.enterText(_reply(), 'for A');
    await _backToList(tester);
    await _request(tester, 'B');
    await tester.enterText(_reply(), 'for B');
    await _leave(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), 'for A');
    await _backToList(tester);
    await _request(tester, 'B');
    expect(_replyText(tester), 'for B');
  });

  testWidgets('Help reopened on the open request shows its unsent reply',
      (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    await tester.enterText(_reply(), 'for A');
    await _leave(tester);

    openOn = SupportSection.requests;
    await _press(tester, find.text('open help'));
    expect(_replyText(tester), 'for A');
  });

  testWidgets('the open reply survives the end of the session', (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    await tester.enterText(_reply(), 'for A');
    AccountSessionFixture.end();
    await _leave(tester);

    AccountSessionFixture.start(accountId: 'account-a');
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), 'for A');
  });

  // While a reply is on its way every reply field waits, so the other
  // request's text is written before the send.
  testWidgets('a late success leaves the other request\'s text alone',
      (tester) async {
    await _open(tester);
    await _sendReplyWithUnsentB(tester);
    send.complete(_answer(_ticket('A')));
    await _settle(tester);
    expect(_replyText(tester), 'for B');
    await _backToList(tester);
    await _request(tester, 'A');
    expect(_replyText(tester), isEmpty);
  });

  testWidgets('a late refused session keeps the reply as its own request\'s',
      (tester) async {
    await _open(tester);
    await _sendReplyWithUnsentB(tester);
    send.complete(_answer(null, 401));
    await _settle(tester);

    expect(find.text('sign in here'), findsOneWidget);
    final draft = support.takeDraft(
        section: 'requests', ticketId: 'A', currentUserId: 'account-a');
    expect(draft?.fields['reply'], 'for A');
  });

  /// The send is refused, the person signs in again and the send goes through.
  Future<void> signInAndSend(WidgetTester tester, String action) async {
    send.complete(_answer(null, 401));
    await _settle(tester);
    await _press(tester, find.text('sign in here'));
    expect(find.byType(SupportCenterScreen), findsOneWidget);
    send = Completer<http.Response>()..complete(_answer(_ticket('N')));
    await _press(tester, find.text(action));
    await _leave(tester);
    await _press(tester, find.text('open help'));
  }

  testWidgets('a request sent after signing in again does not come back',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await signInAndSend(tester, 'Send request');

    await _part(tester, SupportSection.contact);
    expect(_text(tester, 'Subject'), isEmpty);
    expect(_text(tester, 'Message'), isEmpty);
  });

  testWidgets('a report sent after signing in again takes its tick with it',
      (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.bug);
    await tester.enterText(supportField('Subject'), 'Once');
    await tester.enterText(supportField('What happened?'), 'Only once');
    await _press(tester, find.byType(SettingsCheck));
    await _press(tester, find.text('Send bug report'));
    await signInAndSend(tester, 'Send bug report');

    await _part(tester, SupportSection.bug);
    expect(_text(tester, 'Subject'), isEmpty);
    expect(_text(tester, 'What happened?'), isEmpty);
    expect(tester.widget<SettingsCheck>(find.byType(SettingsCheck)).value,
        isFalse);
  });

  testWidgets('a reply sent after signing in again does not come back',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await signInAndSend(tester, 'Send reply');

    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), isEmpty);
  });

  testWidgets('text written while a request is on its way is not dropped',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    await tester.enterText(supportField('Subject'), 'Next');
    await _leave(tester);
    send.complete(_answer(_ticket('N')));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    expect(_text(tester, 'Subject'), 'Next');
  });

  testWidgets('a late failed reply is said under its own request',
      (tester) async {
    final failed = find
        .text(lookupAppLocalizations(const Locale('en')).supportErrorGeneric);
    await _open(tester);
    await _sendReplyWithUnsentB(tester);
    send.complete(_answer(null, 500));
    await _settle(tester);
    expect(failed, findsNothing);

    await _backToList(tester);
    await _request(tester, 'A');
    expect(failed, findsOneWidget);
    expect(_replyText(tester), 'for A');
  });

  /// The send is refused and signing in again builds a new page.
  Future<void> signInAgain(WidgetTester tester) async {
    send.complete(_answer(null, 401));
    await _settle(tester);
    await _press(tester, find.text('sign in here'));
    send = Completer<http.Response>();
  }

  testWidgets('what is cleared after signing in again stays cleared',
      (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.bug);
    await tester.enterText(supportField('Subject'), 'Once');
    await tester.enterText(supportField('What happened?'), 'Only once');
    await _press(tester, find.byType(SettingsCheck));
    await _press(tester, find.text('Send bug report'));
    await signInAgain(tester);
    await tester.enterText(supportField('Subject'), '');
    await tester.enterText(supportField('What happened?'), '');
    await _press(tester, find.byType(SettingsCheck));
    await _leave(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.bug);
    expect(_text(tester, 'Subject'), isEmpty);
    expect(_text(tester, 'What happened?'), isEmpty);
    expect(tester.widget<SettingsCheck>(find.byType(SettingsCheck)).value,
        isFalse);
  });

  testWidgets('a request edited after signing in again fails as edited',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await signInAgain(tester);
    await tester.enterText(supportField('Message'), 'Edited');
    await _press(tester, find.text('Send request'));
    await _leave(tester);
    send.complete(_answer(null, 500));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    expect(_text(tester, 'Subject'), 'Once');
    expect(_text(tester, 'Message'), 'Edited');
  });

  testWidgets('a reply edited after signing in again fails as edited',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await signInAgain(tester);
    await tester.enterText(_reply(), 'edited for A');
    await _press(tester, find.text('Send reply'));
    await _leave(tester);
    send.complete(_answer(null, 500));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), 'edited for A');
  });

  testWidgets('the page built by signing in has the other unsent replies',
      (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.requests);
    await _request(tester, 'B');
    await tester.enterText(_reply(), 'for B');
    await _backToList(tester);
    await _request(tester, 'A');
    await tester.enterText(_reply(), 'for A');
    await _press(tester, find.text('Send reply'));
    await signInAgain(tester);
    await _backToList(tester);
    await _request(tester, 'B');
    expect(_replyText(tester), 'for B');
  });

  testWidgets('one Back leaves Help while a request is still open behind it',
      (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    await _leave(tester);

    await _press(tester, find.text('open help'));
    await _press(tester, find.byTooltip('Back'));
    expect(find.byType(SupportCenterScreen), findsNothing);
  });

  final en = lookupAppLocalizations(const Locale('en'));
  Finder sendFailed() => find.text(en.supportErrorGeneric);

  Future<void> fail(WidgetTester tester) async {
    send.complete(_answer(null, 500));
    await _settle(tester);
  }

  testWidgets('a send that failed after Back is said on its form, once',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _backToList(tester);
    await fail(tester);
    expect(sendFailed(), findsNothing);

    await _part(tester, SupportSection.bug);
    expect(sendFailed(), findsNothing);
    await _backToList(tester);
    await _part(tester, SupportSection.contact);
    expect(sendFailed(), findsOneWidget);
    expect(_text(tester, 'Message'), 'Only once');

    await _backToList(tester);
    await _part(tester, SupportSection.contact);
    expect(sendFailed(), findsNothing);
  });

  testWidgets('a send that failed after leaving Help is said on the next open',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    await fail(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.bug);
    expect(sendFailed(), findsNothing);
    await _backToList(tester);
    await _part(tester, SupportSection.contact);
    expect(sendFailed(), findsOneWidget);
    expect(_text(tester, 'Subject'), 'Once');
    await _leave(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    expect(sendFailed(), findsNothing);
    expect(_text(tester, 'Subject'), 'Once');
  });

  testWidgets('a form already open again gets the failure and the text',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    await fail(tester);

    expect(sendFailed(), findsOneWidget);
    expect(_text(tester, 'Subject'), 'Once');
    expect(_text(tester, 'Message'), 'Only once');
  });

  testWidgets('a failed send is never said to another account', (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    await fail(tester);

    profile
        .setCurrentUser(signedInProfile(accountId: 'account-b').currentUser!);
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.contact);
    expect(sendFailed(), findsNothing);
    expect(_text(tester, 'Subject'), isEmpty);
  });

  testWidgets('the next send takes the earlier failure away', (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _backToList(tester);
    await fail(tester);
    await _part(tester, SupportSection.contact);
    send = Completer<http.Response>();
    await _press(tester, find.text('Send request'));
    expect(sendFailed(), findsNothing);
    send.complete(_answer(_ticket('N')));
    await _settle(tester);
  });

  testWidgets('a success after Back is said at the list, which is not forced',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _backToList(tester);
    send.complete(_answer(_ticket('N')));
    await _settle(tester);
    expect(find.text('Request A'), findsNothing);

    await _part(tester, SupportSection.requests);
    // The toast has gone by now; the sentence at the list stays.
    await tester.pump(const Duration(seconds: 10));
    await _settle(tester);
    expect(find.text(en.supportRequestSentToast), findsOneWidget);
    await _backToList(tester);
    await _part(tester, SupportSection.requests);
    expect(find.text(en.supportRequestSentToast), findsNothing);
    await _backToList(tester);
    await _part(tester, SupportSection.contact);
    expect(_text(tester, 'Message'), isEmpty);
  });

  testWidgets('a success after leaving Help is said at the list',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await _leave(tester);
    send.complete(_answer(_ticket('N')));
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    expect(find.text(en.supportRequestSentToast), findsOneWidget);
    await _leave(tester);
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    expect(find.text(en.supportRequestSentToast), findsNothing);
  });

  testWidgets('a reply sent but not read back is said, and retry only reads',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    failReads = true;
    send.complete(_answer(_ticket('A')));
    await _settle(tester);

    expect(
        find.text('Your reply was sent, but the conversation could not be '
            'refreshed.'),
        findsOneWidget);
    expect(find.text(en.supportErrorLoadRequest), findsNothing);
    // The retry stands under its sentence, at the start of the column (the
    // square stands there, R68).
    expect(
        tester.getTopLeft(find.text('Try again')).dx,
        moreOrLessEquals(
            tester
                .getTopLeft(find.ancestor(
                    of: find.textContaining('could not be refreshed'),
                    matching: find.byType(KubusProblemLine)))
                .dx,
            epsilon: 8));
    failReads = false;
    await _press(tester, find.text('Try again'));
    expect(find.textContaining('could not be refreshed'), findsNothing);
    expect(posts, hasLength(1));
  });

  testWidgets('a reply refused as closed is not called sent', (tester) async {
    await _open(tester);
    await _sendReply(tester);
    failReads = true;
    send.complete(_answer(null, 409));
    await _settle(tester);

    expect(find.textContaining('could not be refreshed'), findsNothing);
    expect(find.text(en.supportErrorLoadRequest), findsOneWidget);
    failReads = false;
    await _press(tester, find.text('Try again'));
    expect(find.text(en.supportErrorLoadRequest), findsNothing);
    expect(posts, hasLength(1));
  });

  ButtonStyleButton button(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));

  testWidgets('a stored reply leaves the field and cannot go twice',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    holdRead = Completer<void>();
    send.complete(_answer(_ticket('A')));
    await _settle(tester);

    expect(_replyText(tester), isEmpty);
    expect(button(tester, 'Send reply').onPressed, isNull);
    await tester.enterText(_reply(), 'next');
    await _press(tester, find.text('Send reply'));
    expect(posts, hasLength(1));

    holdRead!.complete();
    await _settle(tester);
    expect(_replyText(tester), 'next');
    expect(button(tester, 'Send reply').onPressed, isNotNull);
  });

  testWidgets('leaving while the stored reply is read back keeps no copy',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    holdRead = Completer<void>();
    send.complete(_answer(_ticket('A')));
    await _settle(tester);
    await _leave(tester);
    holdRead!.complete();
    await _settle(tester);

    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    expect(_replyText(tester), isEmpty);
  });

  testWidgets('a reply that fails on a page opened meanwhile comes back',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await _leave(tester);
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    await fail(tester);

    expect(sendFailed(), findsOneWidget);
    expect(_replyText(tester), 'for A');
  });

  testWidgets('also when that page has been at the request before',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await _leave(tester);
    await _press(tester, find.text('open help'));
    await _part(tester, SupportSection.requests);
    await _request(tester, 'A');
    await _backToList(tester);
    await fail(tester);
    await _request(tester, 'A');

    expect(_replyText(tester), 'for A');
  });

  // R68: ink, a square in front, at the start, directly above the button.
  void expectAboveButton(WidgetTester tester, String action) {
    final problem = find.ancestor(
        of: sendFailed(), matching: find.byType(KubusProblemLine));
    expect(problem, findsOneWidget);
    final label = find.ancestor(
        of: find.text(action),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
    final above = tester.getRect(problem);
    final below = tester.getRect(label);
    expect(above.left, moreOrLessEquals(below.left, epsilon: 1));
    expect(below.top - above.bottom, inInclusiveRange(0, 34));
  }

  testWidgets('a form says a failed send above its button', (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await fail(tester);
    expectAboveButton(tester, 'Send request');
  });

  testWidgets('a reply says a failed send above its button', (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await fail(tester);
    expectAboveButton(tester, 'Send reply');
  });
  // A refusal by the server (400) names a field only sometimes.
  Future<void> refuse(WidgetTester tester, String error) async {
    send.complete(http.Response(
        jsonEncode({'success': false, 'error': error}), 400,
        headers: {'content-type': 'application/json'}));
    await _settle(tester);
  }

  String? fieldError(WidgetTester tester, Finder field) => tester
      .widget<TextField>(find.descendant(
          of: field, matching: find.byType(TextField), matchRoot: true))
      .decoration!
      .errorText;

  testWidgets('a refusal that names no field does not speak of marked fields',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await refuse(tester, 'kind must be support or bug');

    expect(find.text(en.supportErrorNotSent), findsOneWidget);
    expect(find.text(en.supportErrorInvalid), findsNothing);
    expect(fieldError(tester, supportField('Subject')), isNull);
    expect(fieldError(tester, supportField('Message')), isNull);
    expect(_text(tester, 'Subject'), 'Once');
    expect(_text(tester, 'Message'), 'Only once');
  });

  testWidgets('a refusal that names a field marks it until it is changed',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await refuse(tester, 'subject must be 255 characters or fewer');

    expect(find.text(en.supportErrorInvalid), findsOneWidget);
    expect(fieldError(tester, supportField('Subject')), en.supportErrorNotSent);
    expect(fieldError(tester, supportField('Message')), isNull);
    expect(_text(tester, 'Subject'), 'Once');
    expect(_text(tester, 'Message'), 'Only once');

    await tester.enterText(supportField('Subject'), 'Twice');
    await _settle(tester);
    expect(find.text(en.supportErrorInvalid), findsNothing);
    expect(fieldError(tester, supportField('Subject')), isNull);
  });

  testWidgets('the refused text may be sent again', (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    await refuse(tester, 'message is required');
    send = Completer<http.Response>();
    await _press(tester, find.text('Send request'));
    expect(posts, hasLength(2));
    send.complete(_answer(_ticket('N')));
    await _settle(tester);
  });

  testWidgets('a report links to the field the server names', (tester) async {
    await _open(tester);
    await _part(tester, SupportSection.bug);
    await tester.enterText(supportField('Subject'), 'Once');
    await tester.enterText(supportField('What happened?'), 'Only once');
    await _press(tester, find.text('Send bug report'));
    await refuse(tester, 'message must be text');

    expect(find.byKey(const ValueKey<String>('support_error_message')),
        findsOneWidget);
    expect(fieldError(tester, supportField('What happened?')),
        en.supportErrorNotSent);
  });

  testWidgets('a refused reply marks the reply field only when it is named',
      (tester) async {
    await _open(tester);
    await _sendReply(tester);
    await refuse(tester, 'message is required');

    expect(find.text(en.supportErrorInvalid), findsOneWidget);
    expect(fieldError(tester, _reply()), en.supportErrorNotSent);
    expect(_replyText(tester), 'for A');
    await tester.enterText(_reply(), 'for A, again');
    await _settle(tester);
    expect(find.text(en.supportErrorInvalid), findsNothing);
    expect(fieldError(tester, _reply()), isNull);

    send = Completer<http.Response>();
    await _press(tester, find.text('Send reply'));
    await refuse(tester, 'Invalid ticket ID');
    expect(find.text(en.supportErrorNotSent), findsOneWidget);
    expect(find.text(en.supportErrorInvalid), findsNothing);
    expect(fieldError(tester, _reply()), isNull);
    expect(_replyText(tester), 'for A, again');
  });
  testWidgets('the sentence under a field is whole on a narrow phone at x2',
      (tester) async {
    await _open(tester);
    await _sendRequest(tester);
    tester.view.physicalSize = const Size(320, 1900);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await refuse(tester, 'subject is required');

    final said =
        tester.renderObject<RenderParagraph>(find.text(en.supportErrorNotSent));
    expect(said.didExceedMaxLines, isFalse);
  });
}
