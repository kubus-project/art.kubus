import 'dart:convert';

import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('test-token');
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
