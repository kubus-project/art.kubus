import 'dart:convert';

import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart'
    show memberFailureText;
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';

/// A signed-in account with no wallet: the token names the account id only.
const _walletlessAccount = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _otherWalletlessAccount = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';
const _walletRecipient = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

/// Answers the message API. A restricted recipient gets the one refusal the
/// backend uses for every such case, with no reason.
class _Messages {
  final List<Map<String, dynamic>> creates = <Map<String, dynamic>>[];
  final List<String> paths = <String>[];
  bool recipientRestricted = false;
  List<Map<String, dynamic>> conversationItems = <Map<String, dynamic>>[];

  http.StreamedResponse _json(int status, Object body) => http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: const {'content-type': 'application/json'},
      );

  Future<http.StreamedResponse> handle(
    http.BaseRequest request,
    http.ByteStream body,
  ) async {
    final bytes = await body.toBytes();
    paths.add('${request.method} ${request.url.path}');
    if (request.method == 'POST' && request.url.path == '/api/messages') {
      final creation = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      creates.add(creation);
      if (recipientRestricted) {
        return _json(404, {
          'success': false,
          'errorCode': 'RECIPIENT_UNAVAILABLE',
          'error': 'Recipient unavailable',
        });
      }
      return _json(201, {
        'success': true,
        'data': {
          'id': 'conv-${creates.length}',
          'title': '',
          'isGroup': creation['isGroup'] == true,
          'members': <dynamic>[],
        },
      });
    }
    if (request.method == 'GET' && request.url.path == '/api/messages') {
      return _json(200, {'success': true, 'data': conversationItems});
    }
    if (request.method == 'POST' &&
        request.url.path.startsWith('/api/messages/') &&
        request.url.path.endsWith('/members') &&
        recipientRestricted) {
      return _json(404, {
        'success': false,
        'errorCode': 'RECIPIENT_UNAVAILABLE',
        'error': 'Recipient unavailable',
      });
    }
    return _json(200, {'success': true, 'data': <dynamic>[]});
  }
}

void main() {
  installEmptySecureStorage();

  late _Messages messages;

  setUp(() async {
    messages = _Messages();
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setHttpClient(MockClient.streaming(messages.handle))
      ..setPreferredWalletAddress(null, persist: false);
    AccountSessionFixture.end();
    AccountSessionFixture.start(accountId: _walletlessAccount);
    await pumpEventQueue();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    SocketService().disconnect();
    AccountSessionFixture.end();
    BackendApiService().setPreferredWalletAddress(null, persist: false);
  });

  test('a walletless account starts a conversation with a wallet user',
      () async {
    final outcome = await ChatProvider()
        .createConversationOutcome('', false, const [_walletRecipient]);

    expect(outcome.recipientUnavailable, isFalse);
    expect(outcome.conversation, isNotNull);
    expect(messages.creates, hasLength(1));
    expect(messages.creates.single['members'], const [_walletRecipient]);
    // The sender is the session; the request never names one.
    expect(messages.creates.single.keys,
        unorderedEquals(<String>['title', 'members', 'isGroup']));
  });

  test(
      'a walletless account starts a conversation with another walletless user',
      () async {
    final outcome = await ChatProvider()
        .createConversationOutcome('', false, const [_otherWalletlessAccount]);

    expect(outcome.conversation, isNotNull);
    expect(messages.creates.single['members'], const [_otherWalletlessAccount]);
  });

  test('participants without a wallet are loaded by account id', () async {
    final conversation = Conversation.fromJson({
      'id': 'conv-group',
      'isGroup': true,
      'memberProfiles': [
        {'userId': _otherWalletlessAccount, 'displayName': 'Ben'},
      ],
    });

    await ChatProvider().prefetchParticipantsForTesting([conversation]);

    expect(
      messages.paths.any((p) => p.contains(_otherWalletlessAccount)),
      isTrue,
    );
  });

  test('adding to a direct chat creates a group with every account id',
      () async {
    const newMemberAccount = 'a4e7c2d1-7f38-4a56-9b01-23456789abcd';
    messages.conversationItems = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'direct-existing',
        'isGroup': false,
        'memberCount': 2,
        'memberUserIds': <String>[
          _walletlessAccount,
          _otherWalletlessAccount,
        ],
        'memberProfiles': <Map<String, String>>[
          <String, String>{'userId': _walletlessAccount, 'wallet': ''},
          <String, String>{'userId': _otherWalletlessAccount, 'wallet': ''},
        ],
      },
    ];
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();

    final created = await chat.addMember(
      'direct-existing',
      '',
      memberUserId: newMemberAccount,
    );

    expect(created?.isGroup, isTrue);
    expect(messages.creates, hasLength(1));
    expect(messages.creates.single['isGroup'], isTrue);
    expect(
      messages.creates.single['members'],
      <String>[_otherWalletlessAccount, newMemberAccount],
    );
    expect(messages.paths.where((path) => path.endsWith('/members')), isEmpty);
  });

  test('a direct chat uses a wallet only when its member has no account id',
      () async {
    const newMemberAccount = 'a4e7c2d1-7f38-4a56-9b01-23456789abcd';
    messages.conversationItems = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'direct-with-wallet',
        'isGroup': false,
        'memberCount': 2,
        'memberProfiles': <Map<String, String>>[
          <String, String>{'userId': _walletlessAccount, 'wallet': ''},
          <String, String>{'wallet': _walletRecipient},
        ],
      },
    ];
    final chat = ChatProvider();
    addTearDown(chat.dispose);
    await chat.refreshConversations();

    await chat.addMember(
      'direct-with-wallet',
      '',
      memberUserId: newMemberAccount,
    );

    expect(messages.creates, hasLength(1));
    expect(
      messages.creates.single['members'],
      <String>[_walletRecipient, newMemberAccount],
    );
    expect(messages.paths.where((path) => path.endsWith('/members')), isEmpty);
  });

  test('a chat of two the list has not read yet still becomes a group',
      () async {
    const newMemberAccount = 'a4e7c2d1-7f38-4a56-9b01-23456789abcd';
    messages.conversationItems = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'direct-unread',
        'isGroup': false,
        'memberUserIds': <String>[
          _walletlessAccount,
          _otherWalletlessAccount,
        ],
      },
    ];
    final chat = ChatProvider();
    addTearDown(chat.dispose);

    await chat.addMember('direct-unread', '', memberUserId: newMemberAccount);

    expect(
      messages.creates.single['members'],
      <String>[_otherWalletlessAccount, newMemberAccount],
    );
    expect(
        messages.paths.where(
            (path) => path.startsWith('POST') && path.endsWith('/members')),
        isEmpty);
  });

  test('a restricted recipient is reported as unavailable, with no reason',
      () async {
    messages.recipientRestricted = true;

    final outcome = await ChatProvider()
        .createConversationOutcome('', false, const [_otherWalletlessAccount]);

    expect(outcome.recipientUnavailable, isTrue);
    expect(outcome.conversation, isNull);
    expect(messages.creates, hasLength(1));
  });

  test('adding a restricted member is reported as unavailable', () async {
    messages.recipientRestricted = true;
    final chat = ChatProvider();
    addTearDown(chat.dispose);

    await expectLater(
      chat.addMember(
        'conv-group',
        '',
        memberUserId: _otherWalletlessAccount,
      ),
      throwsA(
        isA<ChatMemberFailure>().having(
          (failure) => failure.code,
          'code',
          'RECIPIENT_UNAVAILABLE',
        ),
      ),
    );
    expect(messages.paths, contains('POST /api/messages/conv-group/members'));
  });

  test('group promotion refusal is preserved without member fallback',
      () async {
    messages.recipientRestricted = true;
    messages.conversationItems = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'direct-existing',
        'isGroup': false,
        'memberWallets': <String>[_otherWalletlessAccount],
      },
    ];
    final chat = ChatProvider()
      ..setCurrentWalletForTesting('11111111111111111111111111111111');
    addTearDown(chat.dispose);
    await chat.refreshConversations();

    await expectLater(
      chat.addMember(
        'direct-existing',
        _walletRecipient,
        genericGroupTitle: 'Group',
      ),
      throwsA(
        isA<ChatMemberFailure>().having(
          (failure) => failure.code,
          'code',
          'RECIPIENT_UNAVAILABLE',
        ),
      ),
    );

    expect(messages.creates, hasLength(1));
    expect(messages.paths.where((path) => path.endsWith('/members')), isEmpty);
    expect(
      memberFailureText(AppLocalizationsEn(), 'RECIPIENT_UNAVAILABLE'),
      'You cannot message this account.',
    );
  });
}
