import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/user_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/messaging/inbox_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

final _mine = qa.qaOwner().walletAddress;

Future<void> _pump(WidgetTester tester, ChatProvider chat, Widget child,
    {Locale locale = const Locale('en'),
    ProfileProvider? profile,
    Size size = const Size(390, 844),
    double textScale = 1}) async {
  addTearDown(chat.dispose);
  final previous = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: child,
    size: size,
    textScale: textScale,
    locale: locale,
    signedInProfile: profile == null ? qa.qaOwner() : null,
    profileProvider: profile,
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<ChatProvider>.value(value: chat),
    ],
    settle: const Duration(milliseconds: 400),
  );
  FlutterError.onError = previous;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

AppLocalizations _l10n(WidgetTester tester, Type type) =>
    AppLocalizations.of(tester.element(find.byType(type).first))!;

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status,
        headers: const <String, String>{'content-type': 'application/json'});

/// The real reads, with the socket side cut off.
class _Real extends ChatProvider {
  _Real({this.rows});

  final List<Conversation>? rows;

  @override
  List<Conversation> get conversations => rows ?? super.conversations;

  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<void> refreshConversations() async {}

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> closeConversation([String? conversationId]) async {}

  /// What a socket event does to the pages.
  void ping() => notifyListeners();
}

/// A members list given as it is.
class _Members extends _Real {
  _Members(this.list);

  final List<Map<String, dynamic>> list;

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      list;
}

Widget _thread({bool group = false}) =>
    ConversationScreen(conversation: threadConversation(group: group));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  var members = 500;
  var messages = 200;
  var profiles = 200;
  var older = 200;
  var memberCalls = 0;
  var profileCalls = 0;
  var olderCalls = 0;
  var removals = <String>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // The profile cache is shared by the whole run.
    await UserService.clearCache();
    installEmptySecureStorage();
    members = 500;
    messages = 200;
    profiles = 200;
    older = 200;
    memberCalls = 0;
    profileCalls = 0;
    olderCalls = 0;
    removals = <String>[];
    BackendApiService().setAuthTokenForTesting('test-token');
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'DELETE') removals.add(path);
      if (path.endsWith('/members') && request.method == 'GET') {
        memberCalls++;
        return members == 200
            ? _json(200, <String, Object?>{
                'success': true,
                'data': <Object?>[
                  <String, Object?>{
                    'wallet_address': threadOther,
                    'user_id': 'u-9',
                  },
                ],
              })
            : _json(members, <String, Object?>{'success': false});
      }
      if (path.contains('/profiles')) {
        printOnFailure('profile ${request.method} $path ${request.url.query}');
        profileCalls++;
        return _json(profiles, <String, Object?>{
          'success': profiles == 200,
          'data': <Object?>[],
        });
      }
      if (path.endsWith('/messages') && request.method == 'GET') {
        if (request.url.queryParameters.containsKey('before')) {
          olderCalls++;
          return _json(older, <String, Object?>{'success': false});
        }
        return messages == 200
            ? _json(200, <String, Object?>{
                'success': true,
                'hasMore': true,
                'nextBefore': 'm1',
                'data': <Object?>[
                  <String, Object?>{
                    'id': 'm1',
                    'conversationId': 't',
                    'senderWallet': _mine,
                    'message': 'An earlier line',
                    'createdAt': DateTime.now().toIso8601String(),
                  },
                ],
              })
            : _json(messages, <String, Object?>{'success': false});
      }
      return _json(
          200, <String, Object?>{'success': true, 'data': <Object?>[]});
    }));
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
  });

  Future<void> rebuildOften(WidgetTester tester, _Real chat) async {
    for (var i = 0; i < 25; i++) {
      chat.ping();
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  List<Conversation> nameless() => <Conversation>[
        Conversation(id: 'n', memberWallets: <String>[threadOther]),
      ];

  testWidgets('the inbox asks a failing members route once', (tester) async {
    final chat = _Real(rows: nameless());
    await _pump(tester, chat, const MessagesScreen());
    await _settle(tester);
    await rebuildOften(tester, chat);
    expect(memberCalls, 1);
    await _close(tester);
  });

  for (final status in <int>[200, 500]) {
    testWidgets(
        'the inbox does not ask again for a profile it did not get ($status)',
        (tester) async {
      members = 200;
      profiles = status;
      final chat = _Real(rows: nameless());
      await _pump(tester, chat, const MessagesScreen());
      await _settle(tester);
      final first = profileCalls;
      await rebuildOften(tester, chat);
      expect(profileCalls, first);
      expect(first, 1);
      await _close(tester);
    });
  }

  testWidgets('opening the thread asks for the members at once',
      (tester) async {
    final chat = _Real();
    await chat.fetchMembers('t');
    expect(memberCalls, 1);
    await _pump(tester, chat, _thread(group: true));
    await _settle(tester);
    expect(memberCalls, 2);
    await rebuildOften(tester, chat);
    expect(memberCalls, 2);
    await _close(tester);
  });

  testWidgets('a refused older page is asked for once over many rebuilds',
      (tester) async {
    older = 500;
    final chat = _Real();
    await _pump(tester, chat, _thread());
    await _settle(tester);
    await rebuildOften(tester, chat);
    expect(olderCalls, 1);
    await _close(tester);
  });

  testWidgets('a failed read is said above the messages that are there',
      (tester) async {
    messages = 500;
    final chat = _Real();
    await _pump(tester, chat, _thread());
    await _settle(tester);
    chat.handleIncomingMessageForTesting(<String, dynamic>{
      'id': 'live',
      'conversation_id': 't',
      'sender_wallet': threadOther,
      'message': 'A new line',
      'content': 'A new line',
      'created_at': DateTime.now().toIso8601String(),
    });
    await _settle(tester);
    final l10n = _l10n(tester, ConversationScreen);
    expect(find.text('A new line'), findsOneWidget);
    expect(find.byType(InboxNotice), findsOneWidget);
    expect(tester.getBottomLeft(find.byType(InboxNotice)).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('A new line')).dy));
    messages = 200;
    await tester.tap(find.text(l10n.commonRetry));
    await _settle(tester);
    expect(find.byType(InboxNotice), findsNothing);
    expect(find.text('An earlier line'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('at double text on 320 the notice keeps its words whole',
      (tester) async {
    messages = 500;
    final chat = _Real();
    await _pump(tester, chat, _thread(),
        locale: const Locale('sl'), size: const Size(320, 844), textScale: 2);
    await _settle(tester);
    chat.handleIncomingMessageForTesting(<String, dynamic>{
      'id': 'live',
      'conversation_id': 't',
      'sender_wallet': threadOther,
      'message': 'A new line',
      'content': 'A new line',
      'created_at': DateTime.now().toIso8601String(),
    });
    await _settle(tester);
    final l10n = _l10n(tester, ConversationScreen);
    // The title has the line; Retry stands under it.
    expect(tester.getSize(find.text(l10n.messagesLoadFailed)).width,
        greaterThan(200));
    expect(tester.getTopLeft(find.text(l10n.commonRetry)).dy,
        greaterThan(tester.getTopLeft(find.text(l10n.messagesLoadFailed)).dy));
    await _close(tester);
  });

  testWidgets('a 403 closes the thread and says so', (tester) async {
    final chat = _Real();
    await _pump(
        tester,
        chat,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(builder: (_) => _thread())),
                      child: const Text('open'),
                    ))));
    await tester.tap(find.text('open'));
    await _settle(tester);
    expect(find.text('An earlier line'), findsOneWidget);
    final l10n = _l10n(tester, ConversationScreen);
    messages = 403;
    await chat.loadMessages('t');
    await _settle(tester);
    expect(find.byType(ConversationScreen), findsNothing);
    expect(find.text('An earlier line'), findsNothing);
    expect(find.text(l10n.messagesConversationRemoved), findsOneWidget);
    expect(chat.messages['t'], isNull);
    await _close(tester);
  });

  for (final locale in <Locale>[const Locale('en'), const Locale('sl')]) {
    testWidgets('a group is left, not deleted (${locale.languageCode})',
        (tester) async {
      members = 200;
      final chat = _Real();
      await _pump(tester, chat, _thread(group: true), locale: locale);
      await _settle(tester);
      final l10n = _l10n(tester, ConversationScreen);
      await tester.tap(find.byTooltip(l10n.commonMore));
      await _settle(tester);
      expect(find.text(l10n.messagesMenuDeleteConversation), findsNothing);
      final item = find.text(l10n.messagesLeaveGroup);
      final error = KubusColorRoles.of(tester.element(item)).destructive;
      expect(tester.widget<Text>(item).style?.color, error);
      await tester.tap(item);
      await _settle(tester);
      expect(
          l10n.messagesLeaveGroupConfirm,
          locale.languageCode == 'en'
              ? 'You will get no more of its messages, and the group goes from your list. If the group is yours, you hand it over to another member first.'
              : 'Sporočil skupine ne dobiš več, skupina pa izgine s tvojega seznama. Če je skupina tvoja, jo najprej predaš drugemu članu.');
      expect(find.text(l10n.messagesLeaveGroupConfirm), findsOneWidget);
      final action = find.widgetWithText(FilledButton, l10n.messagesLeaveGroup);
      expect(
          tester
              .widget<FilledButton>(action)
              .style
              ?.backgroundColor
              ?.resolve(const {}),
          error);
      await tester.tap(action);
      await _settle(tester);
      expect(removals, <String>['/api/messages/t/members']);
      await _close(tester);
    });

    testWidgets(
        'deleting a conversation of two says for whom (${locale.languageCode})',
        (tester) async {
      final chat = _Real();
      await _pump(tester, chat, _thread(), locale: locale);
      await _settle(tester);
      final l10n = _l10n(tester, ConversationScreen);
      await tester.tap(find.byTooltip(l10n.commonMore));
      await _settle(tester);
      expect(find.text(l10n.messagesLeaveGroup), findsNothing);
      await tester.tap(find.text(l10n.messagesMenuDeleteConversation));
      await _settle(tester);
      expect(
          l10n.messagesDeleteConversationBody,
          locale.languageCode == 'en'
              ? 'It is deleted for you only. The other person keeps it, and what they write there will not reach you.'
              : 'Izbriše se samo pri tebi. Drugi osebi ostane, in kar bo pisala vanj, do tebe ne bo prišlo.');
      expect(find.text(l10n.messagesDeleteConversationBody), findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('a session keyed by an address still knows its own member row',
      (tester) async {
    const account = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
    AccountSessionFixture.start(accountId: _mine, wallet: _mine);
    addTearDown(AccountSessionFixture.end);
    final profile = ProfileProvider()
      ..setCurrentUser(UserProfile(
        id: 'profile-row',
        userId: account,
        walletAddress: _mine,
        username: 'me',
        displayName: 'Me Myself',
        bio: '',
        avatar: '',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ));
    final chat = _Members(<Map<String, dynamic>>[
      // Named by account id alone.
      <String, dynamic>{'user_id': account, 'displayName': 'Me Myself'},
      <String, dynamic>{'user_id': 'u-9', 'displayName': 'Vera Example'},
    ]);
    await _pump(
        tester,
        chat,
        ConversationScreen(
            conversation: Conversation(
                id: 't',
                title: 'Atelier',
                isGroup: true,
                createdByUserId: account)),
        profile: profile);
    await _settle(tester);
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byTooltip(l10n.commonMore).first);
    await _settle(tester);
    await tester.tap(find.text(l10n.commonMembers));
    await _settle(tester);
    // The owner, recognised: options for the other person, none for oneself.
    expect(
        find.descendant(
            of: find.byType(MembersDialog),
            matching: find.byIcon(Icons.more_vert)),
        findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert).last);
    await _settle(tester);
    expect(find.text(l10n.messagesMemberOptionsTitle), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Remove member wears the destructive colour', (tester) async {
    members = 200;
    final chat = _Real(rows: <Conversation>[
      Conversation(id: 't', title: 'Atelier', isGroup: true, createdBy: _mine),
    ]);
    await _pump(
        tester, chat, ConversationScreen(conversation: chat.rows!.first));
    await _settle(tester);
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byTooltip(l10n.commonMore).first);
    await _settle(tester);
    await tester.tap(find.text(l10n.commonMembers));
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.more_vert).last);
    await _settle(tester);
    expect(find.text(l10n.messagesMemberOptionsTitle), findsOneWidget);
    expect(find.text(l10n.messagesManageMemberAction), findsNothing);
    bool red(String label) => tester
        .widget<KubusOptionRow>(find.widgetWithText(KubusOptionRow, label))
        .destructive;
    expect(red(l10n.messagesRemoveMemberAction), isTrue);
    expect(red(l10n.messagesTransferOwnershipAction), isFalse);
    await _close(tester);
  });
}
