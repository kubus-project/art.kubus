import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';

const _viewerA = 'viewer-a';
const _viewerB = 'viewer-b';

/// Every request with the account whose credential it carried.
class _Requests {
  final sent = <({String account, String method, String path})>[];
  Completer<void>? holdMessages;
  Completer<void>? holdFirstRead;
  var messageReads = 0;
  var messageIds = <String>['message-1', 'message-2'];

  Iterable<({String account, String method, String path})> by(
    String account,
    bool Function(String method, String path) test,
  ) =>
      sent.where((r) => r.account == account && test(r.method, r.path));

  static String _accountOf(http.Request request) {
    final header = request.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'authorization')
        .map((entry) => entry.value)
        .firstOrNull;
    final parts = (header ?? '').split('.');
    if (parts.length < 2) return '';
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    ) as Map<String, dynamic>;
    return claims['sub'] as String;
  }

  MockClient client() => MockClient((request) async {
        final path = request.url.path;
        sent.add((
          account: _accountOf(request),
          method: request.method,
          path: path,
        ));
        Object data = const <Object>[];
        if (request.method == 'GET' && path.endsWith('/messages')) {
          final read = messageReads += 1;
          final hold = read == 1 ? holdFirstRead : holdMessages;
          if (hold != null) await hold.future;
          data = <Object>[
            for (final id in messageIds)
              <String, Object?>{
                'id': id,
                'conversation_id': 'conversation-a',
                'sender_user_id': 'someone-else',
                'sender_wallet': 'WalletOther1111111111111111111111111111111',
                'message': 'Hello $id',
                'created_at': '2026-12-20T10:00:00.000Z',
              },
          ];
        }
        return http.Response(
          jsonEncode(<String, Object?>{'success': true, 'data': data}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });
}

UserProfile _profileOf(String account) => UserProfile(
      id: account,
      userId: account,
      walletAddress: '',
      username: account,
      displayName: account,
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

void _signIn(String account) {
  AccountSessionFixture.start(accountId: account);
  AccountIdentity.setAccountKey(account);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  late ChatProvider chat;
  late CacheProvider cache;
  late ProfileProvider profile;
  late ThemeProvider theme;
  late _Requests requests;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.resetForTesting();
    _signIn(_viewerA);
    requests = _Requests();
    BackendApiService().setHttpClient(requests.client());
    chat = ChatProvider();
    cache = CacheProvider();
    profile = ProfileProvider()..setCurrentUser(_profileOf(_viewerA));
    theme = ThemeProvider();
  });

  tearDown(() {
    chat.dispose();
    cache.dispose();
    profile.dispose();
    theme.dispose();
    AccountIdentity.resetForTesting();
    AccountSessionFixture.end();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });

  Future<void> open(WidgetTester tester) => tester.pumpWidget(
        MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<ChatProvider>.value(value: chat),
            ChangeNotifierProvider<CacheProvider>.value(value: cache),
            ChangeNotifierProvider<ProfileProvider>.value(value: profile),
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ConversationScreen(
              conversation: Conversation(id: 'conversation-a', title: 'Alpha'),
            ),
          ),
        ),
      );

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  bool messageRead(String method, String path) =>
      method == 'PUT' && path.contains('/messages/message-');

  bool members(String method, String path) => path.endsWith('/members');

  testWidgets('a waiting read mark is not sent as the next account',
      (tester) async {
    await open(tester);
    for (var i = 0;
        i < 40 && !requests.by(_viewerA, messageRead).isNotEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(
      requests.by(_viewerA, messageRead),
      hasLength(1),
      reason: 'the first of two marks has gone, the second still waits',
    );

    _signIn(_viewerB);
    await tester.pump(const Duration(milliseconds: 600));

    expect(requests.by(_viewerB, messageRead), isEmpty);
    await close(tester);
  });

  testWidgets('the next account keeps its own read mark for the same message',
      (tester) async {
    requests.messageIds = <String>['message-1'];
    await open(tester);
    bool markWaits() => (chat.messages['conversation-a'] ?? const [])
        .any((message) => message.readByCurrent);
    for (var i = 0; i < 100 && !markWaits(); i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(markWaits(), isTrue);
    expect(requests.by(_viewerA, messageRead), isEmpty);

    // The next account sees the message before the old timer runs.
    _signIn(_viewerB);
    profile.setCurrentUser(_profileOf(_viewerB));
    await chat.openConversation('conversation-a');
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(requests.by(_viewerA, messageRead), isEmpty);
    await tester.pump(const Duration(seconds: 1));

    // The conversation the earlier account left open speaks for nobody now.
    expect(requests.by(_viewerA, messageRead), isEmpty);
    expect(requests.by(_viewerB, messageRead), isEmpty);
    await close(tester);

    // Opened by the next account, the same message counts as read by it: the
    // earlier account's waiting mark does not hide it.
    await open(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(requests.by(_viewerA, messageRead), isEmpty);
    expect(requests.by(_viewerB, messageRead), hasLength(1));
    await close(tester);
  });

  testWidgets('a thread read before the wallet was known is read again',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final empty = find.text(l10n.messagesWriteFirst, findRichText: true);
    requests
      ..holdFirstRead = Completer<void>()
      ..holdMessages = Completer<void>();
    await open(tester);
    for (var i = 0; i < 40 && requests.messageReads < 1; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(empty, findsNothing);

    // The profile arrives and with it the wallet: the first answer is void.
    unawaited(
        chat.setCurrentWallet('WalletViewerA11111111111111111111111111111'));
    await tester.pump(const Duration(milliseconds: 10));
    requests.holdFirstRead!.complete();
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      expect(empty, findsNothing, reason: 'nobody read an empty thread');
    }
    requests.holdMessages!.complete();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(empty, findsNothing);
    expect(chat.messages['conversation-a'], hasLength(2));
    await close(tester);
    await chat.setCurrentWallet('');
  });

  testWidgets('members are not read as the account that arrives while opening',
      (tester) async {
    requests.holdMessages = Completer<void>();
    await open(tester);
    for (var i = 0; i < 40 && requests.messageReads < 2; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(requests.messageReads, 2, reason: 'openConversation is waiting');

    _signIn(_viewerB);
    final before = requests.by(_viewerB, members).length;
    requests.holdMessages!.complete();
    await tester.pump(const Duration(milliseconds: 100));

    expect(requests.by(_viewerB, members).skip(before), isEmpty);
    await close(tester);
  });
}
