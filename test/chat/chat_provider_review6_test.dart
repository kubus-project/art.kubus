import 'dart:convert';

import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';

const _me = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _other = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status,
        headers: const <String, String>{'content-type': 'application/json'});

Map<String, Object?> _message(String id) => <String, Object?>{
      'id': id,
      'conversationId': 'c',
      'conversation_id': 'c',
      'senderWallet': _other,
      'sender_wallet': _other,
      'message': 'Hello',
      'createdAt': DateTime.now().toIso8601String(),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var members = 200;
  var messages = 200;
  String? messagesError;
  var memberCalls = 0;
  var listed = <Object?>[];

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting('test-token');
    AccountIdentity.setAccountKey(_me);
    members = 200;
    messages = 200;
    messagesError = null;
    memberCalls = 0;
    listed = <Object?>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/members')) {
        memberCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (members == 0) throw http.ClientException('offline');
        return members == 200
            ? _json(200, <String, Object?>{
                'success': true,
                'data': <Object?>[
                  <String, Object?>{'user_id': _me},
                ],
              })
            : _json(members, <String, Object?>{'success': false});
      }
      if (path.endsWith('/api/messages')) {
        return _json(200, <String, Object?>{'success': true, 'data': listed});
      }
      if (path.endsWith('/messages')) {
        if (messages != 200) {
          return _json(messages, <String, Object?>{
            'success': false,
            if (messagesError != null) 'errorCode': messagesError,
          });
        }
        return _json(200, <String, Object?>{
          'success': true,
          'data': <Object?>[_message('m1')],
        });
      }
      return _json(
          200, <String, Object?>{'success': true, 'data': <Object?>[]});
    }));
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  ChatProvider chatProvider() {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    return chat;
  }

  for (final status in <int>[500, 429, 0]) {
    test('a member read that failed with $status is not asked again at once',
        () async {
      final chat = chatProvider();
      var now = DateTime(2026, 12, 23, 12);
      chat.clock = () => now;
      members = status;
      await Future.wait(<Future<void>>[
        chat.fetchMembers('c'),
        chat.fetchMembers('c'),
      ]);
      for (var i = 0; i < 20; i++) {
        await chat.fetchMembers('c');
      }
      expect(memberCalls, 1);

      // The pauses grow, and never pass five minutes.
      for (final pause in <int>[30, 60, 120, 240, 300, 300]) {
        final before = memberCalls;
        now = now.add(Duration(seconds: pause - 1));
        await chat.fetchMembers('c');
        expect(memberCalls, before, reason: 'inside $pause s');
        now = now.add(const Duration(seconds: 2));
        await chat.fetchMembers('c');
        expect(memberCalls, before + 1, reason: 'after $pause s');
      }
    });
  }

  test('a success clears the failure, and a person asks at once', () async {
    final chat = chatProvider();
    var now = DateTime(2026, 12, 23, 12);
    chat.clock = () => now;
    members = 500;
    await chat.fetchMembers('c');
    members = 200;
    expect(await chat.fetchMembers('c', force: true), hasLength(1));
    members = 500;
    now = now.add(const Duration(seconds: 31));
    await chat.fetchMembers('c');
    final before = memberCalls;
    // The first pause again, not the second.
    now = now.add(const Duration(seconds: 31));
    await chat.fetchMembers('c');
    expect(memberCalls, before + 1);
    chat.forgetMemberReadFailure('c');
    await chat.fetchMembers('c');
    expect(memberCalls, before + 2);
  });

  test('another account does not inherit the pause', () async {
    final chat = chatProvider();
    members = 500;
    await chat.fetchMembers('c');
    chat.resetSessionForTesting('accountChanged');
    await chat.fetchMembers('c');
    expect(memberCalls, 2);
  });

  test('a 403 on the thread takes the conversation out of memory', () async {
    final chat = chatProvider();
    await chat.loadMessages('c');
    chat.saveDraft('c', 'half a word');
    await chat.fetchMembers('c');
    messages = 403;
    await chat.loadMessages('c');
    expect(chat.messages['c'], isNull);
    expect(chat.draftFor('c'), isEmpty);
    expect(chat.threadFailure('c'), isNull);
    expect(chat.takeRemovalNotice('c'), isTrue);
  });

  test('a suspended account is not told that the conversation is gone',
      () async {
    final chat = chatProvider();
    await chat.loadMessages('c');
    messages = 403;
    messagesError = 'ACCOUNT_INACTIVE';
    await chat.loadMessages('c');
    expect(chat.messages['c'], hasLength(1));
    expect(chat.takeRemovalNotice('c'), isFalse);
  });

  test('a list that no longer holds a read thread asks, and drops it on 403',
      () async {
    final chat = chatProvider();
    listed = <Object?>[
      <String, Object?>{'id': 'c', 'title': 'Atelier', 'isGroup': true},
    ];
    await chat.refreshConversations();
    await chat.loadMessages('c');
    listed = <Object?>[];
    messages = 403;
    await chat.refreshConversations();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(chat.messages['c'], isNull);
    expect(chat.takeRemovalNotice('c'), isTrue);
  });
}
