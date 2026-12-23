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

http.Response _json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: const <String, String>{'content-type': 'application/json'},
    );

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

  void list(List<String> ids) {
    server.answer = (request) => _json(200, <String, Object?>{
          'success': true,
          'data': request.url.path.endsWith('/api/messages') &&
                  request.method == 'GET'
              ? <Object?>[
                  for (final id in ids) <String, Object?>{'id': id},
                ]
              : <Object?>[],
        });
  }

  void deleted(String id) => chat.handleConversationDeletedForTesting(
      <String, dynamic>{'conversationId': id, 'deletedForUserId': _me});

  test('an unsaid notice goes when the conversation is listed again', () async {
    list(<String>['c']);
    await chat.refreshConversations();
    expect(chat.conversations.map((c) => c.id), <String>['c']);
    deleted('c');
    await chat.refreshConversations();
    expect(chat.takeRemovalNotice('c'), isFalse);
  });

  test(
      'after a delete settled, its late echo says nothing and a later '
      'removal is said', () async {
    list(<String>['c']);
    await chat.refreshConversations();
    list(<String>[]);
    await chat.deleteConversation('c');
    deleted('c');
    expect(chat.takeRemovalNotice('c'), isFalse);
    list(<String>['c']);
    await chat.refreshConversations();
    deleted('c');
    expect(chat.takeRemovalNotice('c'), isTrue);
  });

  test('a leave that settled does not silence a later removal', () async {
    list(<String>['c']);
    await chat.refreshConversations();
    // The server still lists it until the echo of another device is gone.
    await chat.removeMember('c', '', userId: _me, leaving: true);
    deleted('c');
    expect(chat.takeRemovalNotice('c'), isTrue);
  });
}
