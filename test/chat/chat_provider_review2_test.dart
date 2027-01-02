import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _them = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';

http.Response _json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: const <String, String>{'content-type': 'application/json'},
    );

Map<String, Object?> _ok(Object data) =>
    <String, Object?>{'success': true, 'data': data};

/// Every second message is this account's own; old rows carry the send state
/// an earlier build sent along.
Map<String, Object?> _message(int n) => <String, Object?>{
      'id': 'm$n',
      'conversation_id': 'c',
      'sender_user_id': n.isEven ? _me : _them,
      'message': 'Line $n',
      if (n.isEven)
        'data': <String, Object?>{
          'sendStatus': 'sending',
          'clientTempId': 'temp-old-$n',
        },
      'created_at':
          DateTime.utc(2026, 12, 1).add(Duration(minutes: n)).toIso8601String(),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChatProvider chat;
  late List<http.Request> posts;

  void serve(FutureOr<http.Response> Function(http.Request) answer) {
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/messages')) {
        posts.add(request);
      }
      return answer(request);
    }));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AccountIdentity.resetForTesting();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting('test-token');
    AccountIdentity.setAccountKey(_me);
    posts = <http.Request>[];
    chat = ChatProvider();
  });

  tearDown(() {
    chat.dispose();
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  test('own messages of an older page stay through a reload', () async {
    serve((request) {
      if (!request.url.path.endsWith('/messages')) {
        return _json(200, _ok(<Object?>[]));
      }
      final older = request.url.queryParameters['before'] == 'm51';
      return _json(200, <String, Object?>{
        ..._ok(<Object?>[
          for (var n = older ? 50 : 100; n > (older ? 0 : 50); n--) _message(n),
        ]),
        'hasMore': !older,
        'nextBefore': older ? null : 'm51',
      });
    });
    await chat.loadMessages('c');
    await chat.loadOlderMessages('c');
    expect(chat.messages['c'], hasLength(100));
    await chat.loadMessages('c');
    expect(chat.messages['c'], hasLength(100));
  });

  test('an older message with the time of the page edge stays through a reload',
      () async {
    // m50 and m51 were written at the same moment, on two sides of the edge.
    final edge = _message(51)['created_at'];
    serve((request) {
      if (!request.url.path.endsWith('/messages')) {
        return _json(200, _ok(<Object?>[]));
      }
      final older = request.url.queryParameters['before'] == 'm51';
      return _json(200, <String, Object?>{
        ..._ok(<Object?>[
          for (var n = older ? 50 : 100; n > (older ? 0 : 50); n--)
            <String, Object?>{
              ..._message(n),
              if (n == 50) 'created_at': edge,
            },
        ]),
        'hasMore': !older,
        'nextBefore': older ? null : 'm51',
      });
    });
    await chat.loadMessages('c');
    await chat.loadOlderMessages('c');
    await chat.loadMessages('c');
    expect(chat.messages['c']!.map((m) => m.id), <String>[
      for (var n = 100; n > 0; n--) 'm$n',
    ]);
  });

  test('the send state is not sent to the server', () async {
    serve((request) => _json(200, _ok(_message(1))));
    await chat.sendMessage('c', 'Hello');
    final data = (jsonDecode(posts.single.body) as Map)['data'] as Map;
    expect(data.containsKey('sendStatus'), isFalse);
    expect(data['clientTempId'], isNotNull);
  });

  test('a reload during a send does not lose the message', () async {
    final answer = Completer<http.Response>();
    serve((request) => request.method == 'POST'
        ? answer.future
        : _json(200, _ok(<Object?>[])));
    final sending =
        expectLater(chat.sendMessage('c', 'On my way'), throwsA(anything));
    await chat.loadMessages('c');
    expect(chat.messages['c'], hasLength(1), reason: 'still on its way');
    answer.complete(http.Response('no', 500));
    await sending;
    expect(chat.messages['c']!.single.data?['sendStatus'], 'failed');
  });

  test('a page that began before a send keeps its newly confirmed row',
      () async {
    final oldPage = Completer<http.Response>();
    serve((request) {
      if (request.method == 'POST') {
        return _json(
            200,
            _ok(<String, Object?>{
              ..._message(201),
              'message': 'Confirmed while the page was held',
            }));
      }
      return oldPage.future;
    });

    final pageRead = chat.loadMessages('c');
    await Future<void>.delayed(Duration.zero);
    await chat.sendMessage('c', 'Confirmed while the page was held');
    oldPage.complete(_json(200, _ok(<Object?>[])));
    await pageRead;

    expect(chat.messages['c']!.where((message) => message.id == 'm201'),
        hasLength(1));
  });

  test('a confirmed arrival survives a tied page reload and polling read',
      () async {
    final oldPage = Completer<http.Response>();
    final edge = DateTime.utc(2026, 12, 28, 12);
    var reads = 0;
    serve((request) {
      if (request.method == 'POST') {
        return _json(
          200,
          _ok(<String, Object?>{
            'id': 'arrival',
            'conversation_id': 'c',
            'sender_user_id': _me,
            'message': 'Confirmed arrival',
            'created_at': edge.toIso8601String(),
          }),
        );
      }
      reads += 1;
      if (reads == 1) return oldPage.future;
      return _json(
        200,
        _ok(<Object?>[
          <String, Object?>{
            'id': 'page-row',
            'conversation_id': 'c',
            'sender_user_id': _them,
            'message': 'Page row',
            'created_at': edge.toIso8601String(),
          },
          <String, Object?>{
            'id': 'arrival',
            'conversation_id': 'c',
            'sender_user_id': _me,
            'message': 'Confirmed arrival',
            'created_at': edge.toIso8601String(),
          },
        ]),
      );
    });

    final pageRead = chat.loadMessages('c');
    await Future<void>.delayed(Duration.zero);
    await chat.sendMessage('c', 'Confirmed arrival');
    oldPage.complete(_json(
      200,
      _ok(<Object?>[
        <String, Object?>{
          'id': 'page-row',
          'conversation_id': 'c',
          'sender_user_id': _them,
          'message': 'Page row',
          'created_at': edge.toIso8601String(),
        },
      ]),
    ));
    await pageRead;
    expect(chat.messages['c']!.map((message) => message.id).toSet(),
        <String>{'arrival', 'page-row'});
    expect(chat.messages['c']!.where((message) => message.id == 'arrival'),
        hasLength(1));
    expect(chat.messages['c']!.where((message) => message.id == 'page-row'),
        hasLength(1));
  });

  testWidgets('a confirmed arrival survives an incomplete tied poll response',
      (tester) async {
    final pollStarted = Completer<void>();
    final pollAnswer = Completer<http.Response>();
    final edge = DateTime.utc(2026, 12, 28, 12);
    var reads = 0;
    serve((request) {
      if (request.method == 'POST' && request.url.path.endsWith('/messages')) {
        return _json(
          200,
          _ok(<String, Object?>{
            'id': 'poll-arrival',
            'conversation_id': 'c',
            'sender_user_id': _me,
            'message': 'Confirmed during poll',
            'created_at': edge.toIso8601String(),
          }),
        );
      }
      if (request.method == 'GET' && request.url.path.endsWith('/messages')) {
        reads += 1;
        if (reads == 1) {
          return _json(
            200,
            _ok(<Object?>[
              <String, Object?>{
                'id': 'poll-page-row',
                'conversation_id': 'c',
                'sender_user_id': _them,
                'message': 'Page row',
                'created_at': edge.toIso8601String(),
              },
            ]),
          );
        }
        if (reads == 2) {
          pollStarted.complete();
          return pollAnswer.future;
        }
      }
      return _json(200, _ok(<Object?>[]));
    });

    await chat.openConversation('c');
    expect(chat.messages['c']!.map((message) => message.id),
        <String>['poll-page-row']);
    for (var i = 0; i < 40 && !pollStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(pollStarted.isCompleted, isTrue);

    await chat.sendMessage('c', 'Confirmed during poll');
    pollAnswer.complete(_json(
      200,
      _ok(<Object?>[
        <String, Object?>{
          'id': 'poll-page-row',
          'conversation_id': 'c',
          'sender_user_id': _them,
          'message': 'Page row refreshed',
          'created_at': edge.toIso8601String(),
        },
      ]),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }

    expect(chat.messages['c']!.map((message) => message.id).toSet(),
        <String>{'poll-arrival', 'poll-page-row'});
    expect(chat.messages['c']!.where((message) => message.id == 'poll-arrival'),
        hasLength(1));
    expect(
        chat.messages['c']!.where((message) => message.id == 'poll-page-row'),
        hasLength(1));
    expect(
      chat.messages['c']!
          .singleWhere((message) => message.id == 'poll-page-row')
          .message,
      'Page row refreshed',
      reason: 'the held poll response was merged into the cache',
    );
    // Its timers belong to this test's clock; the teardown ends a fresh one.
    chat.dispose();
    chat = ChatProvider();
  });

  test('a list nothing can read is a failure, not loading', () async {
    BackendApiService().setAuthTokenForTesting(null);
    serve((request) => _json(401, <String, Object?>{'success': false}));
    await chat.refreshConversations();
    expect(chat.isLoadingConversations, isFalse);
    expect(chat.conversationsFailure, isNotNull);
  });
}
