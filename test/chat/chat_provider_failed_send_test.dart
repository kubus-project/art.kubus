import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting('test-token');
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') return http.Response('no', 500);
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': <Object?>[]}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  test('a failed send outlives a reload and can be taken back', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await expectLater(
        chat.sendMessage('c', 'On my way', replyToId: 'm1'), throwsA(anything));
    await chat.loadMessages('c');
    final kept = chat.messages['c']!.single;
    expect(kept.message, 'On my way');
    expect(kept.data?['sendStatus'], 'failed');
    expect(kept.data?['replyToId'], 'm1');
    chat.discardFailedMessage('c', kept.id);
    expect(chat.messages['c'], isEmpty);
  });

  test('send ignores a payload with no renderable message content', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);

    await chat.sendMessage(
      'c',
      '  ',
      data: const <String, dynamic>{'internalFlag': true},
    );

    expect(chat.messages['c'], isNull);
  });

  test('failed rows survive eviction of their conversation cache', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await expectLater(
      chat.sendMessage('c', 'Keep this', replyToId: 'reply-1'),
      throwsA(anything),
    );
    final failed = chat.messages['c']!.single;
    for (var index = 0; index < 24; index++) {
      await chat.loadMessages('other-$index');
    }

    expect(chat.messages['c'], hasLength(1));
    expect(chat.messages['c']!.single.id, failed.id);
    expect(chat.messages['c']!.single.data?['clientTempId'], isNotNull);
    expect(chat.messages['c']!.single.data?['replyToId'], 'reply-1');
  });

  test('discarding the failed preview restores the newest remaining message',
      () async {
    final previousTime = DateTime.now().subtract(const Duration(minutes: 2));
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') return http.Response('no', 500);
      if (request.url.path == '/api/messages') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <Object?>[
              <String, Object?>{
                'id': 'c',
                'last_message': 'Prior text',
                'last_message_at': previousTime.toIso8601String(),
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/messages/c/messages') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <Object?>[
              <String, Object?>{
                'id': 'prior',
                'conversation_id': 'c',
                'message': 'Prior text',
                'created_at': previousTime.toIso8601String(),
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': <Object?>[]}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();
    await chat.loadMessages('c');
    await expectLater(
      chat.sendMessage('c', 'Unsent preview'),
      throwsA(anything),
    );
    final failed = chat.messages['c']!.first;
    expect(chat.conversations.single.lastMessage, 'Unsent preview');

    chat.discardFailedMessage('c', failed.id);

    expect(chat.conversations.single.lastMessage, 'Prior text');
    expect(chat.conversations.single.lastMessageAt, previousTime);
  });

  test('discarding the only message asks the server for the preview', () async {
    var listReads = 0;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') return http.Response('no', 500);
      if (request.url.path == '/api/messages') listReads += 1;
      return http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'data': <Object?>[
            if (request.url.path == '/api/messages')
              <String, Object?>{'id': 'c'},
          ],
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();
    await expectLater(chat.sendMessage('c', 'Never sent'), throwsA(anything));
    expect(chat.conversations.single.lastMessage, 'Never sent');
    listReads = 0;

    chat.discardFailedMessage('c', chat.messages['c']!.single.id);
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }

    expect(listReads, 1);
    expect(chat.conversations.single.lastMessage, isNull);
  });

  test('discard clears the matching inbox preview before failed refresh',
      () async {
    final retry = Completer<http.Response>();
    var listReads = 0;
    final previousTime = DateTime.now();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') return http.Response('no', 500);
      if (request.url.path == '/api/messages') {
        listReads += 1;
        if (listReads == 1) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <Object?>[
                <String, Object?>{
                  'id': 'c',
                  'last_message': 'Prior text',
                  'last_message_at': previousTime.toIso8601String(),
                },
              ],
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }
        return retry.future;
      }
      return http.Response('{}', 200);
    }));
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();
    await expectLater(chat.sendMessage('c', 'Discard me'), throwsA(anything));
    expect(chat.conversations.single.lastMessage, 'Discard me');

    chat.discardFailedMessage('c', chat.messages['c']!.single.id);
    for (var i = 0; i < 20 && listReads < 2; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(chat.conversations.single.lastMessage, isNull);
    retry.complete(http.Response('unavailable', 503));
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(chat.conversations.single.lastMessage, isNull);
  });

  test('the per-thread limit retains and can retry a failed reply', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    AccountIdentity.resetForTesting();
    AccountSessionFixture.start(
      accountId: '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f',
    );
    addTearDown(AccountSessionFixture.end);
    final incomingBase = DateTime.utc(2027, 1, 1);
    var posts = 0;
    Map<String, dynamic>? retryBody;
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') {
        posts += 1;
        if (posts == 1) return http.Response('offline', 500);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        retryBody = body;
        final data = body['data'] as Map<String, dynamic>;
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'id': 'server-retry',
              'conversation_id': 'c',
              'message': body['message'],
              'data': data,
              'created_at': incomingBase
                  .add(const Duration(seconds: 200))
                  .toIso8601String(),
            },
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    }));
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await expectLater(
      chat.sendMessage('c', 'Reply text', replyToId: 'target-message'),
      throwsA(anything),
    );
    final failed = chat.messages['c']!.single;
    for (var index = 0; index < 200; index++) {
      chat.handleIncomingMessageForTesting(<String, dynamic>{
        'id': 'new-$index',
        'conversation_id': 'c',
        'sender_user_id': 'someone-else',
        'message': 'New message $index',
        'created_at':
            incomingBase.add(Duration(seconds: index)).toIso8601String(),
      });
    }

    final beforeRetry = chat.messages['c']!;
    expect(beforeRetry, hasLength(201));
    expect(beforeRetry.where((message) => !message.id.startsWith('temp-')),
        hasLength(200));
    expect(beforeRetry, contains(failed));
    expect(failed.data?['replyToId'], 'target-message');
    chat.discardFailedMessage('c', failed.id);
    expect(chat.messages['c'], hasLength(200));
    await chat.sendMessage(
      'c',
      failed.message,
      replyToId: failed.data?['replyToId'] as String?,
      data: <String, dynamic>{'clientTempId': failed.data?['clientTempId']},
    );
    expect(posts, 2);
    expect(retryBody?['replyToId'], 'target-message');
    expect(chat.messages['c']!.any((message) => message.id == 'server-retry'),
        isTrue);
    expect(chat.messages['c'], hasLength(200));
    expect(chat.messages['c']!.first.id, 'server-retry');
  });

  test('a late send confirmation cannot replace a newer conversation preview',
      () async {
    final olderAnswer = Completer<http.Response>();
    final newerAnswer = Completer<http.Response>();
    final now = DateTime.now();
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return body['message'] == 'Older local send'
            ? olderAnswer.future
            : newerAnswer.future;
      }
      if (request.url.path == '/api/messages') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <Object?>[
              <String, Object?>{'id': 'c'}
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{'success': true, 'data': <Object?>[]}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }));
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();

    final olderSend = chat.sendMessage('c', 'Older local send');
    final newerSend = chat.sendMessage('c', 'Newer local send');
    newerAnswer.complete(http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'id': 'newer-server',
          'conversation_id': 'c',
          'message': 'Newer server text',
          'created_at': now.add(const Duration(hours: 1)).toIso8601String(),
        },
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));
    await newerSend;
    olderAnswer.complete(http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{
          'id': 'older-server',
          'conversation_id': 'c',
          'message': 'Older server text',
          'created_at': now.add(const Duration(minutes: 30)).toIso8601String(),
        },
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));
    await olderSend;

    expect(chat.conversations.single.lastMessage, 'Newer server text');
  });

  test('the same words sent before do not take a failed message away', () {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    ChatMessage ok(String id, String status, {String? temp}) => ChatMessage(
          id: id,
          conversationId: 'c',
          senderWallet: 'WalletAaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          message: 'ok',
          data: <String, dynamic>{
            if (status.isNotEmpty) 'sendStatus': status,
            if (temp != null) 'clientTempId': temp,
          },
          createdAt: DateTime(2026, 12, 22, 10),
        );
    final failed = ok('temp-2', 'failed', temp: 'temp-2');
    expect(
        chat.matchesOptimisticMessageForTesting(failed, ok('1', '')), isFalse);
    expect(
        chat.matchesOptimisticMessageForTesting(
            failed, ok('2', '', temp: 'temp-2')),
        isTrue);
    expect(
        chat.matchesOptimisticMessageForTesting(
            ok('temp-3', 'sending', temp: 'temp-3'), ok('3', '')),
        isTrue);
  });

  test('a list never read is loading, and a refused read is a failure',
      () async {
    BackendApiService().setHttpClient(MockClient((request) async =>
        http.Response('{"success":false}', 401, headers: const <String, String>{
          'content-type': 'application/json'
        })));
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    expect(chat.isLoadingConversations, isTrue);
    await chat.refreshConversations();
    expect(chat.isLoadingConversations, isFalse);
    expect(chat.conversationsFailure, ChatInboxFailure.failed);
  });

  test('drafts are kept per conversation and leave with the account', () {
    AccountIdentity.resetForTesting();
    AccountIdentity.setAccountKey('account-a');
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    addTearDown(AccountIdentity.resetForTesting);
    chat.saveDraft('c', 'half a thought');
    chat.saveDraft('d', 'another');
    expect(chat.draftFor('c'), 'half a thought');
    expect(chat.draftFor('d'), 'another');
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    expect(chat.draftFor('c'), isEmpty);
  });
}
