import 'dart:convert';

import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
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

Map<String, Object?> _message(int n) => <String, Object?>{
      'id': 'm$n',
      'conversation_id': 'c',
      'sender_user_id': _them,
      'message': 'Line $n',
      'created_at':
          DateTime.utc(2026, 12, 1).add(Duration(minutes: n)).toIso8601String(),
    };

/// Every request the provider makes, with its decoded body.
class _Server {
  final List<http.Request> requests = <http.Request>[];
  http.Response Function(http.Request request)? answer;

  late final MockClient client = MockClient((request) async {
    requests.add(request);
    return answer?.call(request) ??
        _json(200, <String, Object?>{'success': true, 'data': <Object?>[]});
  });

  Iterable<http.Request> of(String method, String ending) =>
      requests.where((r) => r.method == method && r.url.path.endsWith(ending));

  Map<String, dynamic> body(http.Request request) =>
      jsonDecode(request.body) as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  late ChatProvider chat;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting('test-token');
    AccountIdentity.setAccountKey(_me);
    server = _Server();
    BackendApiService().setHttpClient(server.client);
    chat = ChatProvider();
  });

  tearDown(() {
    chat.dispose();
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  test('a member is removed by account id and handed over by account id',
      () async {
    await chat.removeMember('c', 'WalletX', userId: _them);
    expect(server.body(server.of('DELETE', '/c/members').single),
        <String, dynamic>{'userId': _them});
    await chat.transferOwnership('c', '', userId: _them);
    expect(server.body(server.of('POST', '/c/transfer-owner').single),
        <String, dynamic>{'newOwnerUserId': _them});
  });

  for (final entry in <(int, String?)>[
    (403, 'NOT_CONVERSATION_OWNER'),
    (403, 'NOT_GROUP_CONVERSATION'),
    (404, 'MEMBER_NOT_FOUND'),
    (409, 'OWNER_MUST_TRANSFER'),
    (404, null),
  ]) {
    test('a refused removal says ${entry.$2 ?? 'nothing (older server)'}',
        () async {
      server.answer = (request) => entry.$2 == null
          ? http.Response('Not found', 404)
          : _json(entry.$1, <String, Object?>{
              'success': false,
              'errorCode': entry.$2,
            });
      await expectLater(
        chat.removeMember('c', '', userId: _me),
        throwsA(
            isA<ChatMemberFailure>().having((f) => f.code, 'code', entry.$2)),
      );
      await expectLater(
        chat.transferOwnership('c', '', userId: _them),
        throwsA(
            isA<ChatMemberFailure>().having((f) => f.code, 'code', entry.$2)),
      );
    });
  }

  test('a conversation deleted elsewhere leaves and is told once', () async {
    server.answer = (request) => _json(200, <String, Object?>{
          'success': true,
          'data': request.url.path.endsWith('/messages')
              ? <Object?>[_message(1)]
              : <Object?>[],
        });
    await chat.loadMessages('c');
    chat.handleConversationDeletedForTesting(<String, dynamic>{
      'conversationId': 'c',
      'deletedForUserId': _them,
    });
    expect(chat.messages['c'], isNotNull, reason: 'not addressed to me');
    chat.handleConversationDeletedForTesting(<String, dynamic>{
      'conversationId': 'c',
      'deletedForUserId': _me,
    });
    expect(chat.messages['c'], isNull);
    expect(chat.takeRemovalNotice('c'), isTrue);
    expect(chat.takeRemovalNotice('c'), isFalse);
  });

  test('a retry keeps its client id and the reply goes under both names',
      () async {
    var fail = true;
    server.answer = (request) {
      if (request.method != 'POST') {
        return _json(
            200, <String, Object?>{'success': true, 'data': <Object?>[]});
      }
      if (fail) return http.Response('no', 500);
      return _json(200, <String, Object?>{
        'success': true,
        'replayed': true,
        'data': _message(7),
      });
    };
    await expectLater(
        chat.sendMessage('c', 'On my way', replyToId: 'm1'), throwsA(anything));
    final failed = chat.messages['c']!.single;
    fail = false;
    chat.discardFailedMessage('c', failed.id);
    await chat
        .sendMessage('c', 'On my way', replyToId: 'm1', data: <String, dynamic>{
      'clientTempId': failed.data!['clientTempId'],
    });
    final posts = server.of('POST', '/c/messages').map(server.body).toList();
    expect(posts, hasLength(2));
    expect(posts[1]['data']['clientTempId'], posts[0]['data']['clientTempId']);
    expect(posts[1]['replyTo'], 'm1');
    expect(posts[1]['replyToId'], 'm1');
    expect(chat.messages['c']!.single.id, 'm7', reason: 'a replay is success');
  });

  test('an upload carries a client id', () async {
    server.answer = (request) =>
        _json(200, <String, Object?>{'success': true, 'data': <Object?>[]});
    await chat.uploadAttachment('c', utf8.encode('hi'), 'a.txt', 'text/plain');
    final post = server.of('POST', '/c/messages').single;
    expect(post.body, contains('name="clientTempId"'));
  });

  test('older pages are asked for one at a time and kept by a reload',
      () async {
    var fail = false;
    server.answer = (request) {
      if (!request.url.path.endsWith('/messages')) {
        return _json(
            200, <String, Object?>{'success': true, 'data': <Object?>[]});
      }
      if (fail) return http.Response('no', 500);
      final older = request.url.queryParameters['before'] == 'm51';
      return _json(200, <String, Object?>{
        'success': true,
        'data': <Object?>[
          for (var n = older ? 50 : 100; n > (older ? 0 : 50); n--) _message(n),
        ],
        'hasMore': !older,
        'nextBefore': older ? null : 'm51',
      });
    };
    await chat.loadMessages('c');
    expect(chat.hasOlderMessages('c'), isTrue);

    fail = true;
    await chat.loadOlderMessages('c');
    expect(chat.olderMessagesFailed('c'), isTrue);
    expect(chat.messages['c'], hasLength(50));

    fail = false;
    server.requests.clear();
    final first = chat.loadOlderMessages('c');
    final second = chat.loadOlderMessages('c');
    expect(chat.isLoadingOlderMessages('c'), isTrue);
    await Future.wait(<Future<void>>[first, second]);
    final asked = server.of('GET', '/c/messages').single;
    expect(asked.url.queryParameters['before'], 'm51');
    expect(asked.url.queryParameters['limit'], '50');
    expect(chat.messages['c'], hasLength(100));
    expect(chat.hasOlderMessages('c'), isFalse);

    await chat.loadMessages('c');
    expect(chat.messages['c'], hasLength(100),
        reason: 'the reading place stays');
    expect(chat.hasOlderMessages('c'), isFalse);
  });

  test('a server without older pages shows none', () async {
    server.answer = (request) => _json(200, <String, Object?>{
          'success': true,
          'data': <Object?>[_message(1)],
        });
    await chat.loadMessages('c');
    expect(chat.hasOlderMessages('c'), isFalse);
  });
}
