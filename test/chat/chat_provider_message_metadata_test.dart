import 'dart:convert';

import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/signed_in_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('token');
  });

  test('sendMessage updates conversation metadata and order', () async {
    final sentAt = DateTime.utc(2025, 1, 1, 12, 0, 0);

    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/messages' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'conv_a',
                  'title': 'Alpha',
                  'is_group': false,
                  'member_wallets': ['wallet_me', 'wallet_a'],
                  'last_message': 'old a',
                  'last_message_at': '2024-01-01T00:00:00Z',
                },
                {
                  'id': 'conv_b',
                  'title': 'Beta',
                  'is_group': false,
                  'member_wallets': ['wallet_me', 'wallet_b'],
                  'last_message': 'old b',
                  'last_message_at': '2024-01-02T00:00:00Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.path == '/api/messages/conv_b/messages' &&
            request.method == 'POST') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'id': 'msg_1',
                'conversation_id': 'conv_b',
                'sender_wallet': 'wallet_me',
                'message': 'new message',
                'created_at': sentAt.toIso8601String(),
              }
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.path == '/api/profiles/batch' &&
            request.method == 'POST') {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response('Not Found', 404);
      }),
    );

    final provider = ChatProvider();
    await provider.refreshConversations();

    expect(provider.conversations.first.id, 'conv_a');

    await provider.sendMessage('conv_b', 'new message');

    expect(provider.conversations.first.id, 'conv_b');
    expect(provider.conversations.first.lastMessage, 'new message');
    expect(
      provider.conversations.first.lastMessageAt?.isAtSameMomentAs(sentAt),
      isTrue,
    );
  });

  test('incoming socket message inserts and increments unread when closed', () {
    final provider = ChatProvider()
      ..setCurrentWalletForTesting('wallet_me')
      ..handleIncomingMessageForTesting({
        'event': 'message:received',
        'data': {
          'message': {
            'id': 'socket_msg_1',
            'conversation_id': 'conv_socket',
            'sender_wallet': 'wallet_other',
            'message': 'hello from socket',
            'created_at': '2025-01-02T12:00:00Z',
          },
        },
      });

    expect(provider.messages['conv_socket'], hasLength(1));
    expect(provider.messages['conv_socket']!.single.id, 'socket_msg_1');
    expect(provider.unreadCounts['conv_socket'], 1);
    expect(
      provider.debugResourceSnapshot['lastIncomingConversationId'],
      'conv_socket',
    );
  });

  test('duplicate socket and polling payloads appear once', () {
    final provider = ChatProvider()..setCurrentWalletForTesting('wallet_me');
    final payload = {
      'conversationId': 'conv_dupe',
      'message': {
        'id': 'dupe_msg_1',
        'conversationId': 'conv_dupe',
        'senderWallet': 'wallet_other',
        'message': 'same message',
        'createdAt': '2025-01-02T12:00:00Z',
      },
    };

    provider.handleIncomingMessageForTesting(payload);
    provider.handleIncomingMessageForTesting(payload);

    expect(provider.messages['conv_dupe'], hasLength(1));
    expect(provider.unreadCounts['conv_dupe'], 1);
  });

  test('DM socket aliases with the same event ID increment unread once', () {
    final provider = ChatProvider()..setCurrentWalletForTesting('wallet_me');
    final message = <String, dynamic>{
      'id': 'message_event_42',
      'conversationId': 'conv_event_alias',
      'senderWallet': 'wallet_other',
      'message': 'one persisted message',
      'createdAt': '2025-01-02T12:00:00Z',
    };

    provider.handleIncomingMessageForTesting(<String, dynamic>{
      'event': 'message:received',
      'eventId': 'message_event_42',
      'data': <String, dynamic>{'message': message},
    });
    provider.handleIncomingMessageForTesting(<String, dynamic>{
      'event': 'chat:new-message',
      'eventId': 'message_event_42',
      'data': <String, dynamic>{'message': message},
    });

    expect(provider.messages['conv_event_alias'], hasLength(1));
    expect(
        provider.messages['conv_event_alias']!.single.id, 'message_event_42');
    expect(provider.unreadCounts['conv_event_alias'], 1);
  });

  test('open conversation receives incoming message without unread increment',
      () {
    final provider = ChatProvider()
      ..setCurrentWalletForTesting('wallet_me')
      ..setOpenConversationForTesting('conv_open')
      ..handleIncomingMessageForTesting({
        'message': {
          'id': 'open_msg_1',
          'conversation_id': 'conv_open',
          'sender_wallet': 'wallet_other',
          'message': 'visible immediately',
          'created_at': '2025-01-02T12:00:00Z',
        },
      });

    expect(provider.messages['conv_open'], hasLength(1));
    expect(provider.unreadCounts['conv_open'], 0);
  });

  group('walletless identity and explicit members', () {
    const aliceId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const bobId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
    const members = <String>[aliceId, bobId];

    tearDown(AccountIdentity.resetForTesting);

    test('incoming message keeps explicit memberUserIds on the conversation',
        () {
      final provider = ChatProvider()..setCurrentWalletForTesting('wallet_me');
      provider.conversations
          .add(Conversation(id: 'conv_m', memberUserIds: members));

      provider.handleIncomingMessageForTesting({
        'conversationId': 'conv_m',
        'message': {
          'id': 'msg_m1',
          'conversationId': 'conv_m',
          'senderWallet': 'wallet_other',
          'message': 'latest',
          'createdAt': '2025-01-02T12:00:00Z',
        },
      });

      final conversation = provider.conversations.single;
      expect(conversation.lastMessage, 'latest');
      expect(conversation.memberUserIds, members);
    });

    test('renaming a conversation keeps explicit memberUserIds', () async {
      BackendApiService().setHttpClient(
        MockClient((request) async {
          if (request.url.path == '/api/messages/conv_m/rename' &&
              request.method == 'PATCH') {
            return http.Response(
              jsonEncode({'success': true}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('Not Found', 404);
        }),
      );
      final provider = ChatProvider()..setCurrentWalletForTesting('wallet_me');
      provider.conversations
          .add(Conversation(id: 'conv_m', memberUserIds: members));

      await provider.renameConversation('conv_m', 'Renamed');

      final conversation = provider.conversations.single;
      expect(conversation.title, 'Renamed');
      expect(conversation.memberUserIds, members);
    });

    test(
        'a walletless echo from another account never matches my optimistic send',
        () {
      addTearDown(AccountSessionFixture.end);
      final createdAt = DateTime.now();
      // The optimistic send of a walletless session carries no wallet and no
      // sender user id, exactly as ChatProvider.sendMessage builds it.
      final optimistic = ChatMessage(
        id: 'temp-1',
        conversationId: 'conv_w',
        senderWallet: '',
        message: 'same text',
        data: const <String, dynamic>{'sendStatus': 'sending'},
        createdAt: createdAt,
        readByCurrent: true,
      );
      ChatMessage echo(String id, String senderUserId) => ChatMessage(
            id: id,
            conversationId: 'conv_w',
            senderWallet: '',
            senderUserId: senderUserId,
            message: 'same text',
            createdAt: createdAt,
          );
      final provider = ChatProvider()
        ..setIdentityOwnerForTesting(signedInProfile(accountId: aliceId));

      expect(
        provider.matchesOptimisticMessageForTesting(
          optimistic,
          echo('msg_b', bobId),
        ),
        isFalse,
      );
      expect(
        provider.matchesOptimisticMessageForTesting(
          optimistic,
          echo('msg_a', aliceId),
        ),
        isTrue,
      );
    });
  });
}
