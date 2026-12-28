import 'dart:convert';

import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/messaging/inbox_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _nameless = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
const _third = '9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM';

const _myWallet = '4Nd1mYgBHbCkyQbyXfmTGvkAGT4nYbNqpFAcPsFTAm7w';

http.Response _json(Object body) => http.Response(jsonEncode(body), 200,
    headers: const <String, String>{'content-type': 'application/json'});

/// A provider whose list is exactly [rows].
class _Rows extends ChatProvider {
  _Rows(this.rows);

  final List<Conversation> rows;

  @override
  List<Conversation> get conversations => rows;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final posted = <http.Request>[];
  var rows = <Object?>[];

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    BackendApiService().setAuthTokenForTesting('test-token');
    AccountIdentity.setAccountKey(_me);
    posted.clear();
    rows = <Object?>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      if (request.method != 'GET') posted.add(request);
      final path = request.url.path;
      if (request.method == 'GET' && path.endsWith('/members')) {
        return _json(<String, Object?>{
          'success': true,
          'data': <Object?>[
            <String, Object?>{'wallet_address': _nameless},
            <String, Object?>{'user_id': _me},
          ],
        });
      }
      if (request.method == 'GET' && path.endsWith('/api/messages')) {
        return _json(<String, Object?>{'success': true, 'data': rows});
      }
      if (request.method == 'POST' && path.endsWith('/api/messages')) {
        return _json(<String, Object?>{
          'success': true,
          'data': <String, Object?>{'id': 'c9', 'isGroup': true},
        });
      }
      return _json(<String, Object?>{'success': true, 'data': <Object?>[]});
    }));
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  test('a forced member read skips what a list row seeded', () async {
    rows = <Object?>[
      <String, Object?>{
        'id': 'c',
        'isGroup': true,
        'memberProfiles': <Object?>[
          <String, Object?>{'wallet': _third, 'displayName': 'Seeded'},
        ],
      },
    ];
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();
    expect(await chat.fetchMembers('c'), hasLength(1));
    final fresh = await chat.fetchMembers('c', force: true);
    expect(fresh, hasLength(2));
  });

  for (final title in <String?>[_nameless, '7xKX...AsU', null]) {
    test('a third person never makes an address the group title ($title)',
        () async {
      rows = <Object?>[
        <String, Object?>{
          'id': 'c',
          'isGroup': false,
          if (title != null) 'title': title,
          'memberWallets': <Object?>[_nameless],
        },
      ];
      final chat = ChatProvider()..setCurrentWalletForTesting(_myWallet);
      addTearDown(chat.dispose);
      await chat.refreshConversations();
      await chat.addMember('c', _third, genericGroupTitle: 'Skupina');
      final created = posted.singleWhere(
          (r) => r.method == 'POST' && r.url.path.endsWith('/api/messages'));
      final sent = jsonDecode(created.body) as Map<String, dynamic>;
      expect(sent['title'], 'Skupina');
    });
  }

  test('a named counterpart still names the new group', () async {
    rows = <Object?>[
      <String, Object?>{
        'id': 'c',
        'isGroup': false,
        'title': 'Gallery Sample',
        'memberWallets': <Object?>[_nameless],
      },
    ];
    final chat = ChatProvider()..setCurrentWalletForTesting(_myWallet);
    addTearDown(chat.dispose);
    await chat.refreshConversations();
    await chat.addMember('c', _third, genericGroupTitle: 'Skupina');
    final created = posted.singleWhere(
        (r) => r.method == 'POST' && r.url.path.endsWith('/api/messages'));
    expect((jsonDecode(created.body) as Map)['title'], 'Gallery Sample');
  });

  test('the send state never goes to the server', () async {
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    try {
      await chat.sendMessage('c', 'On my way');
    } catch (_) {}
    expect(posted, isNotEmpty);
    expect(posted.map((r) => r.body).join(), isNot(contains('sendStatus')));
  });

  group('search never shows an address', () {
    Conversation row({String? title, String? name, String? last}) =>
        Conversation(
          id: 'c',
          title: title,
          lastMessage: last,
          memberWallets: const <String>[_nameless],
          counterpartProfile: name == null
              ? null
              : ConversationMemberProfile(wallet: _nameless, displayName: name),
        );

    for (final (label, conversation) in <(String, Conversation)>[
      ('a wallet title', row(title: _nameless, last: 'See you there.')),
      ('a wallet name', row(name: _nameless, last: 'See you there.')),
      ('a short address', row(title: '7xKX...AsU', last: 'See you there.')),
    ]) {
      test(label, () {
        final chat = _Rows(<Conversation>[conversation]);
        addTearDown(chat.dispose);
        final hits = searchConversations(chat.rows, chat, '7xKX');
        expect(hits.map((h) => h.preview), everyElement('See you there.'));
      });
    }
  });
}
