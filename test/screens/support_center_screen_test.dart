import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/legal_document_link_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/signed_in_profile.dart';
import '../support/support_page_fixture.dart';

const _authToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
    'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
    'signature';

/// Answers at once with nothing stored in secure storage. Unmocked, a guest's
/// session read waits out its timeout in widget tests.
const _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

const _ticketId = 'ticket-1';

Map<String, Object?> _ticket({
  String id = _ticketId,
  String subject = 'Map does not load',
  String status = 'open',
  String kind = 'support',
  List<Map<String, Object?>>? messages,
}) {
  return <String, Object?>{
    'id': id,
    'subject': subject,
    'message': 'The map stays blank after sign-in.',
    'kind': kind,
    'status': status,
    'priority': 'normal',
    'created_at': '2026-10-08T09:00:00.000Z',
    'updated_at': '2026-10-08T10:00:00.000Z',
    if (messages != null) 'messages': messages,
  };
}

Map<String, Object?> _openingMessage() => <String, Object?>{
      'id': null,
      'sender_type': 'user',
      'message': 'The map stays blank after sign-in.',
      'created_at': '2026-10-08T09:00:00.000Z',
    };

http.Response _ok(Object? data, {int status = 200}) => http.Response(
      jsonEncode(<String, Object?>{'success': true, 'data': data}),
      status,
      headers: {'content-type': 'application/json'},
    );

http.Response _error(int status, String message, {String? retryAfter}) =>
    http.Response(
      jsonEncode(<String, Object?>{'success': false, 'error': message}),
      status,
      headers: {
        'content-type': 'application/json',
        if (retryAfter != null) 'retry-after': retryAfter,
      },
    );

typedef _Handler = Future<http.Response> Function(http.Request request);

class _Backend {
  _Backend(this.handler);

  final _Handler handler;
  final List<http.Request> requests = <http.Request>[];

  List<http.Request> requestsTo(String method, String pathSuffix) => requests
      .where((r) => r.method == method && r.url.path.endsWith(pathSuffix))
      .toList();
}

/// Stands in for the sign-in route. Completing it establishes a session, as
/// the real journey does, then returns to the screen that asked for it.
class _FakeSignInRoute extends StatelessWidget {
  const _FakeSignInRoute({this.token = _authToken});

  /// The session the journey establishes. A different token models a new sign-in.
  final String token;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () {
            api.setAuthTokenForTesting(token);
            Navigator.of(context).pop();
          },
          child: const Text('Complete sign-in'),
        ),
      ),
    );
  }
}

/// Resolved lazily so the singleton is created inside a test zone.
BackendApiService get api => BackendApiService();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async => null);
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(_authToken);
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
    api.setHttpClient(createPlatformHttpClient());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, null);
  });

  /// Installs a fake backend. Requests are recorded for assertions.
  _Backend backend(_Handler handler) {
    final fake = _Backend(handler);
    api.setHttpClient(MockClient((request) async {
      fake.requests.add(request);
      return fake.handler(request);
    }));
    return fake;
  }

  /// Advances the fake clock enough for futures, animations and rebuilds.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    SupportSection section = SupportSection.faq,
    Locale locale = const Locale('en'),
    double textScale = 1.0,
    Size size = const Size(800, 1000),
    bool signedIn = true,
    bool supportEnabled = true,
    bool dark = false,
    Map<String, WidgetBuilder>? routes,
    // The signed-in account, held by the owner (ProfileProvider) behind a
    // session token for it. Without one the session is an anonymous token.
    String? accountId,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final owner =
        accountId == null ? null : signedInProfile(accountId: accountId);
    if (owner == null) api.setAuthTokenForTesting(signedIn ? _authToken : null);
    final themes = ThemeProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SupportCenterProvider>(
            create: (_) =>
                SupportCenterProvider(supportEnabled: supportEnabled),
          ),
          ...islandProviders(profile: owner),
        ],
        child: MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: themes.lightTheme,
          darkTheme: themes.darkTheme,
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          routes: routes ??
              <String, WidgetBuilder>{
                '/sign-in': (_) => const _FakeSignInRoute(),
              },
          home: SupportCenterScreen(initialSection: section),
        ),
      ),
    );
    await settle(tester);
  }

  Finder field(String label) => supportField(label);

  /// Scrolls to the words and presses them; the page is longer than a phone.
  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await settle(tester);
    await tester.tap(finder);
    await settle(tester);
  }

  Finder replyField() => supportField('Reply', type: TextField);

  group('FAQ', () {
    testWidgets('is visible to a guest and answers expand without a request',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, signedIn: false);

      expect(find.text('What is art.kubus?'), findsOneWidget);
      await tester.tap(find.text('What is art.kubus?'));
      await settle(tester);
      expect(
        find.text(
          'An open art map for exploring artworks, exhibitions and cultural spaces.',
        ),
        findsOneWidget,
      );
      expect(fake.requests, isEmpty);
    });

    testWidgets('tells a rights holder how to ask for removal', (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, signedIn: false);

      const question =
          'I hold rights in something shown here. How do I ask for its removal?';
      await tester.ensureVisible(find.text(question));
      await tester.pump();
      await tester.tap(find.text(question));
      await settle(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(SupportCenterScreen)))!;
      expect(find.textContaining('support@kubus.site'), findsOneWidget);
      expect(find.textContaining('needs no legal action'), findsOneWidget);
      final link = tester.widget<LegalDocumentLinkAction>(
          find.byType(LegalDocumentLinkAction));
      expect(link.document, LegalDocument.takedownNotice);
      final answer = find.textContaining('needs no legal action');
      final action = find.ancestor(
        of: find.text(l10n.settingsLegalOpenTakedown),
        matching: find.byType(TextButton),
      );
      expect(
        tester.getRect(action).left,
        closeTo(tester.getRect(answer).left, 1),
      );
      expect(tester.getSize(action).height, greaterThanOrEqualTo(44));
      expect(fake.requests, isEmpty);
    });
  });

  group('contact and bug forms', () {
    testWidgets('empty contact form shows required errors and sends nothing',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.contact);

      await press(tester, find.text('Send request'));
      await settle(tester);

      expect(find.text('This field is required.'), findsNWidgets(2));
      expect(fake.requestsTo('POST', '/api/support/tickets'), isEmpty);
    });

    testWidgets('whitespace-only subject is required', (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.contact);

      await tester.enterText(field('Subject'), '     ');
      await tester.enterText(field('Message'), 'Some detail');
      await press(tester, find.text('Send request'));
      await settle(tester);
      expect(find.text('This field is required.'), findsOneWidget);
    });

    testWidgets('an over-long subject is refused with a message, not cut off',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.contact);

      await tester.enterText(field('Subject'), 'a' * 300);
      await settle(tester);
      final subject = tester.widget<TextFormField>(field('Subject'));
      expect(subject.controller!.text.length, 300);
      expect(find.text('300/255'), findsOneWidget);
      expect(find.text('Use 255 characters or fewer.'), findsOneWidget);

      await tester.enterText(field('Message'), 'Some detail');
      await press(tester, find.text('Send request'));
      await settle(tester);
      expect(fake.requestsTo('POST', '/api/support/tickets'), isEmpty);
    });

    testWidgets('the counter and the limit count UTF-16 units like the server',
        (tester) async {
      final fake = backend((request) async {
        if (request.method == 'POST') return _ok(_ticket(), status: 201);
        return _ok(<Object?>[]);
      });
      await pumpScreen(tester, section: SupportSection.contact);

      // 2501 emoji are 5002 UTF-16 units: over the 5000 limit, with a message.
      await tester.enterText(field('Subject'), 'Emoji limit');
      await tester.enterText(field('Message'), '\u{1F600}' * 2501);
      await settle(tester);
      expect(find.text('5002/5000'), findsOneWidget);
      expect(find.text('Use 5000 characters or fewer.'), findsOneWidget);
      await press(tester, find.text('Send request'));
      await settle(tester);
      expect(fake.requestsTo('POST', '/api/support/tickets'), isEmpty);

      // 2500 emoji are exactly 5000 units: accepted and sent once.
      await tester.enterText(field('Message'), '\u{1F600}' * 2500);
      await settle(tester);
      expect(find.text('5000/5000'), findsOneWidget);
      await press(tester, find.text('Send request'));
      await settle(tester);
      expect(fake.requestsTo('POST', '/api/support/tickets'), hasLength(1));
    });

    const problem = 'Check the highlighted fields and try again.';

    bool focused(WidgetTester tester, String label) => tester
        .widget<EditableText>(find.descendant(
            of: field(label), matching: find.byType(EditableText)))
        .focusNode
        .hasFocus;

    testWidgets('Write: no links, and the first missing field takes the focus',
        (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.contact);

      await press(tester, find.text('Send request'));

      expect(find.text(problem), findsOneWidget);
      for (final id in ['subject', 'message']) {
        expect(find.byKey(ValueKey<String>('support_error_$id')), findsNothing);
      }
      expect(focused(tester, 'Subject'), isTrue);
    });

    testWidgets('Report a problem: the links stand 13 px under the sentence',
        (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.bug);

      await press(tester, find.text('Send bug report'));

      final link = find.descendant(
          of: find.byKey(const ValueKey<String>('support_error_subject')),
          matching: find.text('Subject'));
      expect(
        tester.getRect(link).top - tester.getRect(find.text(problem)).bottom,
        moreOrLessEquals(13, epsilon: .5),
      );
      expect(focused(tester, 'Subject'), isTrue);
    });

    testWidgets('a field with a fault has a destructive frame', (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.contact);

      await press(tester, find.text('Send request'));

      for (final label in ['Subject', 'Message']) {
        final decorator = find.descendant(
            of: field(label), matching: find.byType(InputDecorator));
        final decoration = tester.widget<InputDecorator>(decorator).decoration;
        final red = KubusColorRoles.of(tester.element(decorator)).destructive;
        expect(decoration.errorText, isNotNull, reason: label);
        expect(decoration.errorBorder!.borderSide.color, red, reason: label);
        expect(decoration.focusedErrorBorder!.borderSide.color, red,
            reason: label);
      }
    });

    testWidgets('a support answer and a problem line set text alike',
        (tester) async {
      backend((request) async {
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            status: 'pending',
            messages: <Map<String, Object?>>[
              {
                'id': 'm-1',
                'sender_type': 'admin',
                'message': 'Could you try a hard refresh?',
                'created_at': '2026-10-08T12:00:00.000Z',
              },
            ],
          ));
        }
        return _ok(<Object?>[_ticket(status: 'pending')]);
      });
      await pumpScreen(tester, section: SupportSection.requests);
      await press(tester, find.text('Map does not load'));
      await press(tester, find.text('Send reply'));

      double gap(String words) {
        final text = find.text(words);
        final row = find.ancestor(of: text, matching: find.byType(Row)).first;
        final square =
            find.descendant(of: row, matching: find.byType(ColoredBox));
        return tester.getRect(text).left - tester.getRect(square.first).right;
      }

      expect(
          gap('Could you try a hard refresh?'), gap('This field is required.'));
    });

    testWidgets('a visible error is a live alert that carries its message',
        (tester) async {
      final handle = tester.ensureSemantics();
      backend((_) async => _error(429, 'Too many', retryAfter: '3600'));
      await pumpScreen(tester, section: SupportSection.requests);

      final alert = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.liveRegion == true,
      );
      expect(alert, findsOneWidget);
      expect(tester.getSemantics(alert).flagsCollection.isLiveRegion, isTrue);
      final message = find.descendant(
        of: alert,
        matching: find.text('Too many requests. Try again in about an hour.'),
      );
      expect(message, findsOneWidget);
      expect(
        tester.getSemantics(message).label,
        'Too many requests. Try again in about an hour.',
      );
      handle.dispose();
    });

    testWidgets('contact request posts the contract body without email',
        (tester) async {
      final fake = backend((request) async {
        if (request.method == 'POST') {
          return _ok(_ticket(), status: 201);
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(tester, section: SupportSection.contact);

      await tester.enterText(field('Subject'), '  Map does not load  ');
      await tester.enterText(
        field('Message'),
        '  The map stays blank after sign-in.  ',
      );
      await press(tester, find.text('Send request'));
      await settle(tester);

      final posts = fake.requestsTo('POST', '/api/support/tickets');
      expect(posts, hasLength(1));
      expect(jsonDecode(posts.single.body), <String, dynamic>{
        'subject': 'Map does not load',
        'message': 'The map stays blank after sign-in.',
        'kind': 'support',
      });
      expect(find.text('Request sent to support.'), findsOneWidget);
      // Success opens the request history with the new ticket.
      expect(find.text('Map does not load'), findsOneWidget);
    });

    testWidgets('bug report exposes reproduction fields and posts kind bug',
        (tester) async {
      final fake = backend((request) async {
        if (request.method == 'POST') {
          return _ok(_ticket(kind: 'bug'), status: 201);
        }
        return _ok(<Object?>[]);
      });
      await pumpScreen(tester, section: SupportSection.bug);

      expect(find.text('Steps to reproduce'), findsNothing);
      await press(tester, find.text('Add details'));
      expect(find.text('Steps to reproduce'), findsOneWidget);
      expect(find.text('Expected behaviour'), findsOneWidget);
      expect(find.text('Actual behaviour'), findsOneWidget);
      expect(find.text('Include device platform'), findsOneWidget);

      await tester.enterText(field('Subject'), 'Crash on upload');
      await tester.enterText(field('What happened?'), 'The upload stops.');
      await tester.enterText(field('Steps to reproduce'), '1. Open editor');
      await tester.enterText(field('Expected behaviour'), 'Upload finishes');
      await tester.enterText(field('Actual behaviour'), 'Spinner forever');
      await press(tester, find.text('Send bug report'));
      await settle(tester);

      final body = jsonDecode(
        fake.requestsTo('POST', '/api/support/tickets').single.body,
      ) as Map<String, dynamic>;
      expect(body['kind'], 'bug');
      expect(body['subject'], 'Crash on upload');
      expect(body['message'], contains('Steps to reproduce:\n1. Open editor'));
      expect(body['message'], contains('Actual behavior:\nSpinner forever'));
      expect(body.containsKey('email'), isFalse);
    });

    testWidgets('a composed bug report over 5000 characters is blocked',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.bug);
      await press(tester, find.text('Add details'));

      await tester.enterText(field('Subject'), 'Long');
      await tester.enterText(field('What happened?'), 'a' * 3000);
      await tester.enterText(field('Steps to reproduce'), 'b' * 3000);
      await tester.enterText(field('Expected behaviour'), 'c');
      await tester.enterText(field('Actual behaviour'), 'd');
      await press(tester, find.text('Send bug report'));
      await settle(tester);

      expect(
        find.text('The report is too long. Shorten it to 5000 characters.'),
        findsOneWidget,
      );
      expect(fake.requestsTo('POST', '/api/support/tickets'), isEmpty);
    });

    testWidgets('guest submit prompts sign-in and sends nothing',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester,
          section: SupportSection.contact, signedIn: false);

      await tester.enterText(field('Subject'), 'Need help');
      await tester.enterText(field('Message'), 'Please call me back');
      await press(tester, find.text('Send request'));
      await settle(tester);

      expect(fake.requestsTo('POST', '/api/support/tickets'), isEmpty);
      // The draft is kept for when the visitor returns from sign-in.
      expect(
        tester.widget<TextFormField>(field('Subject')).controller!.text,
        'Need help',
      );
    });

    testWidgets('429 keeps the draft and states the rate limit',
        (tester) async {
      backend((request) async {
        if (request.method == 'POST') {
          return _error(429, 'Too many requests', retryAfter: '120');
        }
        return _ok(<Object?>[]);
      });
      await pumpScreen(tester, section: SupportSection.contact);

      await tester.enterText(field('Subject'), 'Still broken');
      await tester.enterText(field('Message'), 'Details here');
      await press(tester, find.text('Send request'));
      await settle(tester);

      expect(
        find.text('Too many requests. Try again in about an hour.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextFormField>(field('Subject')).controller!.text,
        'Still broken',
      );
    });

    testWidgets('400 from the server shows the field-check message',
        (tester) async {
      backend((request) async {
        if (request.method == 'POST') {
          return _error(400, 'message is required');
        }
        return _ok(<Object?>[]);
      });
      await pumpScreen(tester, section: SupportSection.contact);

      await tester.enterText(field('Subject'), 'Valid subject');
      await tester.enterText(field('Message'), 'Valid message');
      await press(tester, find.text('Send request'));
      await settle(tester);

      expect(
        find.text('Check the highlighted fields and try again.'),
        findsOneWidget,
      );
    });
  });

  group('requests', () {
    testWidgets('an empty history shows the empty state', (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.requests);

      expect(find.text('No requests yet.'), findsOneWidget);
    });

    testWidgets('a failed load shows an error and a retry action',
        (tester) async {
      // The API fails every request, so the error persists until the visitor
      // retries.
      var failing = true;
      backend((_) async {
        if (failing) return _error(500, 'boom');
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(tester, section: SupportSection.requests);

      expect(
        find.text(
          'Your requests could not be loaded. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      failing = false;
      await press(tester, find.text('Try again'));
      await settle(tester);
      expect(find.text('Map does not load'), findsOneWidget);
    });

    testWidgets('a guest sees a sign-in prompt and no request is sent',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[]));
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        signedIn: false,
      );

      expect(find.text('Sign in to contact support'), findsOneWidget);
      expect(fake.requests, isEmpty);
    });

    testWidgets('a 401 from the history endpoint shows the sign-in prompt',
        (tester) async {
      backend((_) async => _error(401, 'Unauthorized'));
      await pumpScreen(tester, section: SupportSection.requests);

      expect(find.text('Sign in to contact support'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('a 403 without account identity explains the session problem',
        (tester) async {
      backend((_) async => _error(403, 'Account identity is required'));
      await pumpScreen(tester, section: SupportSection.requests);

      expect(
        find.text(
          'Your session cannot be used for support requests. Sign out, sign in again, then retry.',
        ),
        findsOneWidget,
      );
      expect(find.text('Sign in to contact support'), findsNothing);
    });

    testWidgets('detail shows the conversation, then a reply refreshes it',
        (tester) async {
      var replied = false;
      final fake = backend((request) async {
        if (request.method == 'POST') {
          replied = true;
          return _ok(<String, Object?>{
            'id': 'm-2',
            'sender_type': 'user',
            'message': 'Still blank on Android.',
            'created_at': '2026-10-08T11:00:00.000Z',
          }, status: 201);
        }
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            status: replied ? 'open' : 'pending',
            messages: <Map<String, Object?>>[
              _openingMessage(),
              {
                'id': 'm-1',
                'sender_type': 'admin',
                'message': 'Could you try a hard refresh?',
                'created_at': '2026-10-08T12:00:00.000Z',
              },
              if (replied)
                {
                  'id': 'm-2',
                  'sender_type': 'user',
                  'message': 'Still blank on Android.',
                  'created_at': '2026-10-08T11:00:00.000Z',
                },
            ],
          ));
        }
        return _ok(<Object?>[_ticket(status: 'pending')]);
      });
      await pumpScreen(tester, section: SupportSection.requests);

      await tester.tap(find.text('Map does not load'));
      await settle(tester);

      expect(find.text('Support team · 8 Oct 2026'), findsOneWidget);
      expect(find.text('Could you try a hard refresh?'), findsOneWidget);
      expect(find.textContaining('Waiting for your reply'), findsOneWidget);

      await tester.enterText(replyField(), 'Still blank on Android.');
      await press(tester, find.text('Send reply'));
      await settle(tester);

      final posts = fake.requestsTo('POST', '/replies');
      expect(posts, hasLength(1));
      expect(jsonDecode(posts.single.body),
          {'message': 'Still blank on Android.'});
      expect(find.text('Still blank on Android.'), findsOneWidget);
    });

    testWidgets(
        'a 409 on reply reloads the request into read-only closed state',
        (tester) async {
      var closed = false;
      backend((request) async {
        if (request.method == 'POST') {
          closed = true;
          return _error(409, 'Ticket is closed');
        }
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            status: closed ? 'closed' : 'open',
            messages: <Map<String, Object?>>[_openingMessage()],
          ));
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(tester, section: SupportSection.requests);

      await tester.tap(find.text('Map does not load'));
      await settle(tester);
      await tester.enterText(replyField(), 'One more thing');
      await press(tester, find.text('Send reply'));
      await settle(tester);

      expect(
        find.text('This request is closed, so it cannot take a reply.'),
        findsOneWidget,
      );
      expect(find.text('This request is closed'), findsOneWidget);
      expect(
        find.text(
          'Closed requests are read-only. If you still need help, send a new request.',
        ),
        findsOneWidget,
      );
      expect(replyField(), findsNothing);
    });

    testWidgets('a closed request shows no composer and links to a new request',
        (tester) async {
      backend((request) async {
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            status: 'closed',
            messages: <Map<String, Object?>>[_openingMessage()],
          ));
        }
        return _ok(<Object?>[_ticket(status: 'closed')]);
      });
      await pumpScreen(tester, section: SupportSection.requests);

      await tester.tap(find.text('Map does not load'));
      await settle(tester);

      expect(replyField(), findsNothing);
      expect(find.text('Send reply'), findsNothing);
      await press(tester, find.text('Write a new one'));
      await settle(tester);
      expect(find.text('Send request'), findsOneWidget);
    });

    testWidgets('user text renders as plain text and long words wrap',
        (tester) async {
      final longWord = 'x' * 400;
      backend((request) async {
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            messages: <Map<String, Object?>>[
              {
                'id': null,
                'sender_type': 'user',
                'message': '<b>bold</b> **markdown** $longWord',
                'created_at': '2026-10-08T09:00:00.000Z',
              },
            ],
          ));
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        size: const Size(320, 640),
        textScale: 2.0,
      );

      await tester.tap(find.text('Map does not load'));
      await settle(tester);

      expect(find.textContaining('<b>bold</b> **markdown**'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a slow response for a request the visitor left is ignored',
        (tester) async {
      final slowFirst = Completer<http.Response>();
      backend((request) async {
        if (request.url.path.endsWith('/ticket-a')) return slowFirst.future;
        if (request.url.path.endsWith('/ticket-b')) {
          return _ok(_ticket(
            id: 'ticket-b',
            subject: 'Second request',
            messages: <Map<String, Object?>>[_openingMessage()],
          ));
        }
        return _ok(<Object?>[
          _ticket(id: 'ticket-a', subject: 'First request'),
          _ticket(id: 'ticket-b', subject: 'Second request'),
        ]);
      });
      await pumpScreen(tester, section: SupportSection.requests);

      await tester.tap(find.text('First request'));
      await settle(tester);
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      await tester.tap(find.text('Second request'));
      await settle(tester);
      expect(find.text('Second request'), findsOneWidget);

      // The first request answers after the second is on screen.
      slowFirst.complete(_ok(_ticket(
        id: 'ticket-a',
        subject: 'First request',
        messages: <Map<String, Object?>>[_openingMessage()],
      )));
      await settle(tester);

      expect(find.text('First request'), findsNothing);
      expect(find.text('Second request'), findsOneWidget);
    });

    testWidgets('finishing sign-in from My requests loads the history',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[_ticket()]));
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        signedIn: false,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await settle(tester);
      // The protected-action sheet offers the existing-account path.
      await tester.tap(find.text('Already have an account? Sign in'));
      await settle(tester);
      await tester.tap(find.text('Complete sign-in'));
      await settle(tester);

      // No second tap: the history is already loaded once the session exists.
      expect(find.text('Map does not load'), findsOneWidget);
      expect(fake.requestsTo('GET', '/api/support/tickets'), hasLength(1));
    });

    testWidgets('with support switched off My requests makes no ticket calls',
        (tester) async {
      final fake = backend((_) async => _ok(<Object?>[_ticket()]));
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        supportEnabled: false,
      );

      expect(
        find.text(
          // Finding 8 of the first review (lead): the part is "Questions".
          'Support requests are not available right now. Questions are still open.',
        ),
        findsOneWidget,
      );
      expect(find.text('Map does not load'), findsNothing);
      expect(fake.requests, isEmpty);
    });

    testWidgets('the refresh control and back control expose labels',
        (tester) async {
      backend((_) async => _ok(<Object?>[_ticket()]));
      await pumpScreen(tester, section: SupportSection.requests);

      expect(find.text('Refresh'), findsOneWidget);
      await tester.tap(find.text('Map does not load'));
      await settle(tester);
      expect(find.byTooltip('Back'), findsOneWidget);
    });
  });

  group('layout matrix', () {
    final longSubject = 'Subject that keeps going ' * 12;
    final longMessage = 'Unbroken ${'m' * 300} then ordinary words. ' * 14;

    for (final width in <double>[320, 390, 820, 1440]) {
      for (final dark in <bool>[false, true]) {
        final mode = dark ? 'dark' : 'light';

        testWidgets(
            'long request detail, empty and error states fit at ${width.toInt()} wide in $mode with 2.0 text',
            (tester) async {
          var failing = false;
          var empty = false;
          backend((request) async {
            if (failing) return _error(500, 'boom');
            if (request.url.path.endsWith('/$_ticketId')) {
              return _ok(_ticket(
                subject: longSubject,
                messages: <Map<String, Object?>>[
                  {
                    'id': null,
                    'sender_type': 'user',
                    'message': longMessage,
                    'created_at': '2026-10-08T09:00:00.000Z',
                  },
                  {
                    'id': 'm-1',
                    'sender_type': 'admin',
                    'message': longMessage,
                    'created_at': '2026-10-08T12:00:00.000Z',
                  },
                ],
              ));
            }
            // The list row stays short so it can be tapped on screen; the
            // detail carries the long subject and conversation.
            if (empty) return _ok(<Object?>[]);
            return _ok(<Object?>[_ticket(subject: 'Short row')]);
          });
          await pumpScreen(
            tester,
            section: SupportSection.requests,
            size: Size(width, 900),
            textScale: 2.0,
            dark: dark,
          );

          // Error state with a retry action first.
          expect(tester.takeException(), isNull);
          failing = true;
          await press(tester, find.text('Refresh'));
          await settle(tester);
          expect(find.text('Try again'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Empty history.
          // One failure offers one action (R61).
          expect(find.text('Refresh'), findsNothing);
          failing = false;
          empty = true;
          await press(tester, find.text('Try again'));
          await settle(tester);
          expect(find.text('No requests yet.'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Long content in the detail view.
          empty = false;
          await press(tester, find.text('Refresh'));
          await settle(tester);
          await tester.tap(find.text('Short row'));
          await settle(tester);
          expect(find.byTooltip('Back'), findsOneWidget);
          expect(find.text(longSubject), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('layout and locale', () {
    for (final section in SupportSection.values) {
      testWidgets(
          '${section.name} renders at 320 width with 2.0 text scale without overflow',
          (tester) async {
        backend((_) async => _ok(<Object?>[_ticket()]));
        await pumpScreen(
          tester,
          section: section,
          size: const Size(320, 640),
          textScale: 2.0,
        );

        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Slovenian locale renders Slovenian navigation and form labels',
        (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(
        tester,
        section: SupportSection.contact,
        locale: const Locale('sl'),
      );

      // R57: the page's name is the word in squares.
      expect(
        tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
        'Pomoč',
      );
      expect(find.text('Zadeva'), findsOneWidget);
      expect(find.text('Sporočilo'), findsOneWidget);
      expect(find.text('Pošlji zahtevek'), findsOneWidget);
    });
  });

  group('section tabs and refused sessions', () {
    const freshToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
        'eyJleHAiOjQ3MzM4NTYwMDAsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MjIyMjIyMjIyMjIyMjIyMjIyMjIyIn0.'
        'signature';

    /// A new session of the same person as [_authToken]: only their own request
    /// may still be on the page when they come back.
    const renewedToken = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
        'eyJleHAiOjQ3MzM4NTYwMDEsIndhbGxldEFkZHJlc3MiOiJXYWxsZXRUZXN0MTExMTExMTExMTExMTExMTExMTExMTExMTExMSJ9.'
        'signature';

    /// Sign-in route for a journey that establishes [freshToken].
    Map<String, WidgetBuilder> freshSignIn() => <String, WidgetBuilder>{
          '/sign-in': (_) => const _FakeSignInRoute(token: freshToken),
        };

    testWidgets('the four parts are cubes and the current one is selected',
        (tester) async {
      final handle = tester.ensureSemantics();
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.contact);

      for (final section in SupportSection.values) {
        final cube =
            find.byKey(ValueKey<String>('cube:support-${section.name}'));
        expect(cube, findsOneWidget);
        expect(
          tester.getSemantics(cube).flagsCollection.isSelected,
          section == SupportSection.contact
              ? Tristate.isTrue
              : Tristate.isFalse,
          reason: section.name,
        );
      }
      await press(
          tester, find.byKey(const ValueKey<String>('cube:support-requests')));
      expect(find.text('No requests yet.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a cube is reached and pressed with the keyboard',
        (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(tester, section: SupportSection.faq);

      final cube = find.byKey(const ValueKey<String>('cube:support-contact'));
      Focus.of(tester.element(find.descendant(
              of: cube, matching: find.byType(GestureDetector))))
          .requestFocus();
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(find.text('Send request'), findsOneWidget);
    });

    testWidgets(
        'a 401 from the history opens sign-in without repeating the call',
        (tester) async {
      var calls = 0;
      backend((_) async {
        calls += 1;
        return _error(401, 'Invalid or expired token');
      });
      await pumpScreen(tester, section: SupportSection.requests);
      expect(find.text('Sign in to contact support'), findsOneWidget);
      expect(calls, 1);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await settle(tester);

      // The stored session was refused, so the route opens directly; the
      // protected-action gate would see a token and do nothing.
      expect(find.text('Complete sign-in'), findsOneWidget);
      expect(calls, 1, reason: 'opening sign-in must not repeat the request');
    });

    testWidgets('a fresh sign-in after a refused session reloads the history',
        (tester) async {
      final fake = backend((request) async {
        final authorised =
            request.headers['authorization'] == 'Bearer $freshToken';
        if (!authorised) return _error(401, 'Invalid or expired token');
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        routes: freshSignIn(),
      );
      expect(find.text('Sign in to contact support'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await settle(tester);
      await tester.tap(find.text('Complete sign-in'));
      await settle(tester);

      expect(find.text('Map does not load'), findsOneWidget);
      expect(fake.requestsTo('GET', '/api/support/tickets'), hasLength(2));
    });

    testWidgets('a 401 on an open request offers sign-in instead of a dead end',
        (tester) async {
      final fake = backend((request) async {
        if (request.url.path.endsWith('/$_ticketId')) {
          return _error(401, 'Invalid or expired token');
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(tester, section: SupportSection.requests);

      await tester.tap(find.text('Map does not load'));
      await settle(tester);

      expect(find.text('Sign in to contact support'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(
        fake.requestsTo('GET', '/api/support/tickets/$_ticketId'),
        hasLength(1),
      );
    });

    testWidgets('an incomplete bug report scrolls to its first missing field',
        (tester) async {
      backend((_) async => _ok(<Object?>[]));
      await pumpScreen(
        tester,
        section: SupportSection.bug,
        size: const Size(390, 600),
      );
      Future<void> fill(String label, String text) async {
        await tester.ensureVisible(field(label));
        await tester.enterText(field(label), text);
        await settle(tester);
      }

      await fill('What happened?', 'Blank map');
      // Subject is left empty at the top of the form; Send is at the bottom,
      // so the field is below the fold when the submit is tapped.
      await tester.ensureVisible(find.text('Send bug report'));
      await settle(tester);
      expect(
        tester.getRect(field('Subject')).top,
        lessThan(tester.getRect(find.byType(CustomScrollView)).top),
        reason: 'the empty subject starts above the visible area',
      );
      await press(tester, find.text('Send bug report'));
      await settle(tester);

      final list = tester.getRect(find.byType(CustomScrollView));
      final missing = tester.getRect(field('Subject'));
      expect(missing.top, greaterThanOrEqualTo(list.top));
      expect(missing.bottom, lessThanOrEqualTo(list.bottom));
      expect(find.text('This field is required.'), findsOneWidget);
    });

    testWidgets('a refused session on send opens sign-in and keeps the draft',
        (tester) async {
      backend((request) async {
        if (request.method == 'POST') return _error(401, 'Invalid token');
        return _ok(<Object?>[]);
      });
      await pumpScreen(
        tester,
        section: SupportSection.contact,
        routes: freshSignIn(),
      );
      await tester.enterText(field('Subject'), 'Kept subject');
      await tester.enterText(field('Message'), 'Kept message');
      await press(tester, find.text('Send request'));
      await settle(tester);

      expect(find.text('Complete sign-in'), findsOneWidget);
      await tester.tap(find.text('Complete sign-in'));
      await settle(tester);

      expect(
        tester.widget<TextFormField>(field('Subject')).controller!.text,
        'Kept subject',
      );
      expect(
        tester.widget<TextFormField>(field('Message')).controller!.text,
        'Kept message',
      );
    });

    testWidgets(
        'a draft refused for one account is never restored to another account',
        (tester) async {
      backend((request) async {
        if (request.method == 'POST') return _error(401, 'Invalid token');
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            messages: <Map<String, Object?>>[_openingMessage()],
          ));
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        routes: freshSignIn(),
        accountId: 'account-a',
      );
      await tester.tap(find.text('Map does not load'));
      await settle(tester);
      await tester.enterText(replyField(), 'Account A private reply');
      await press(tester, find.text('Send reply'));
      await settle(tester);
      expect(find.text('Complete sign-in'), findsOneWidget);

      final support = tester
          .element(find.byType(SupportCenterScreen, skipOffstage: false))
          .read<SupportCenterProvider>();
      // Account B signs in next: A's text is dropped, not restored to B.
      expect(
        support.takeDraft(
          section: SupportSection.requests.name,
          ticketId: _ticketId,
          currentUserId: 'account-b',
        ),
        isNull,
      );
    });

    testWidgets('the refused account still gets its own draft back',
        (tester) async {
      backend((request) async {
        if (request.method == 'POST') return _error(401, 'Invalid token');
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            messages: <Map<String, Object?>>[_openingMessage()],
          ));
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        routes: freshSignIn(),
        accountId: 'account-a',
      );
      await tester.tap(find.text('Map does not load'));
      await settle(tester);
      await tester.enterText(replyField(), 'Account A private reply');
      await press(tester, find.text('Send reply'));
      await settle(tester);

      final support = tester
          .element(find.byType(SupportCenterScreen, skipOffstage: false))
          .read<SupportCenterProvider>();
      final draft = support.takeDraft(
        section: SupportSection.requests.name,
        ticketId: _ticketId,
        currentUserId: 'account-a',
      );
      expect(draft?.fields['reply'], 'Account A private reply');
    });

    testWidgets('a refused session on reply opens sign-in for the request',
        (tester) async {
      backend((request) async {
        if (request.method == 'POST') return _error(401, 'Invalid token');
        if (request.url.path.endsWith('/$_ticketId')) {
          return _ok(_ticket(
            messages: <Map<String, Object?>>[_openingMessage()],
          ));
        }
        return _ok(<Object?>[_ticket()]);
      });
      await pumpScreen(
        tester,
        section: SupportSection.requests,
        routes: <String, WidgetBuilder>{
          '/sign-in': (_) => const _FakeSignInRoute(token: renewedToken),
        },
      );
      await tester.tap(find.text('Map does not load'));
      await settle(tester);
      await tester.enterText(replyField(), 'Reply that was refused');
      await press(tester, find.text('Send reply'));
      await settle(tester);

      expect(find.text('Complete sign-in'), findsOneWidget);
      await tester.tap(find.text('Complete sign-in'));
      await settle(tester);

      expect(find.text('Map does not load'), findsOneWidget);
      expect(
        tester.widget<TextField>(replyField()).controller!.text,
        'Reply that was refused',
      );
    });
  });
}
