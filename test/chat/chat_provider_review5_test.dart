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
const _mine = '9xQeWvG816bUx9EPjHmaT23yvVM2ZWbrrpZb9PusVFin';
const _other = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status,
        headers: const <String, String>{'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var members = 200;
  var readSuccess = true;
  var reactions = 200;

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting('test-token');
    AccountIdentity.setAccountKey(_me);
    members = 200;
    readSuccess = true;
    reactions = 200;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.url.path.endsWith('/read')) {
        return _json(200, <String, Object?>{'success': readSuccess});
      }
      if (request.url.path.endsWith('/reactions')) {
        return _json(reactions, <String, Object?>{});
      }
      if (request.url.path.endsWith('/members')) {
        return members == 200
            ? _json(200, <String, Object?>{
                'success': true,
                'data': <Object?>[
                  <String, Object?>{'user_id': _me},
                ],
              })
            : _json(members, <String, Object?>{'success': false});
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

  test('one read message takes one off the unread count', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    for (final id in <String>['m1', 'm2', 'm3']) {
      chat.handleIncomingMessageForTesting(<String, dynamic>{
        'id': id,
        'conversation_id': 'c',
        'sender_wallet': _other,
        'message': 'Hello',
        'content': 'Hello',
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    expect(chat.unreadCounts['c'], 3);
    chat.markMessageReadLocal('c', 'm1');
    await chat.markMessageRead('c', 'm1');
    expect(chat.unreadCounts['c'], 2);
  });

  test('a reaction the server refuses is not left standing', () async {
    final chat = ChatProvider()..setCurrentWalletForTesting(_mine);
    addTearDown(chat.dispose);
    chat.handleIncomingMessageForTesting(<String, dynamic>{
      'id': 'm1',
      'conversation_id': 'c',
      'sender_wallet': _other,
      'message': 'Hello',
      'created_at': DateTime.now().toIso8601String(),
    });
    chat.handleMessageReactionForTesting(<String, dynamic>{
      'conversationId': 'c',
      'messageId': 'm1',
      'reactions': <Object?>[
        <String, Object?>{
          'emoji': 'a',
          'count': 1,
          'reactors': <String>[_other],
        },
      ],
    });
    List<List<Object>> shown() => [
          for (final r in chat.messages['c']!.single.reactions)
            [r.emoji, r.count, ...r.reactors],
        ];

    await chat.toggleReaction('c', 'm1', 'a');
    expect(shown(), [
      ['a', 2, _other, _mine],
    ]);

    reactions = 500;
    // Neither taking it away nor a second one is accepted.
    await chat.toggleReaction('c', 'm1', 'a');
    await chat.toggleReaction('c', 'm1', 'b');
    expect(shown(), [
      ['a', 2, _other, _mine],
    ]);

    reactions = 200;
    await chat.toggleReaction('c', 'm1', 'a');
    expect(shown(), [
      ['a', 1, _other],
    ]);
  });

  test('a refused conversation read keeps the unread badge', () async {
    readSuccess = false;
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    chat.handleIncomingMessageForTesting(<String, dynamic>{
      'id': 'unread-1',
      'conversation_id': 'c',
      'sender_wallet': _other,
      'message': 'Hello',
      'created_at': DateTime.now().toIso8601String(),
    });

    await chat.openConversation('c');

    expect(chat.unreadCounts['c'], 1);
  });

  test('a member read that failed is not kept as an empty list', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    var now = DateTime.now();
    chat.clock = () => now;
    members = 500;
    expect(await chat.fetchMembers('c'), isEmpty);
    members = 200;
    // Review 6, ruling 1: a failed read is not asked again for 30 seconds.
    now = now.add(const Duration(seconds: 31));
    expect(await chat.fetchMembers('c'), hasLength(1));
  });

  test('a forced member read that failed says so and keeps the list', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    expect(await chat.fetchMembers('c'), hasLength(1));
    members = 429;
    await expectLater(
        chat.fetchMembers('c', force: true), throwsA(isA<StateError>()));
    expect(await chat.fetchMembers('c'), hasLength(1));
  });
}
