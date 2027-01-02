import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/messages_inbox_fixture.dart';
import '../../support/messages_thread_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;
import '../../support/qa_font_loader.dart';

Finder _key(String key) => find.byKey(Key(key));
Finder _thread(String id) => find.byKey(ValueKey<String>('desktop-thread-$id'));

TextEditingController _field(WidgetTester tester) =>
    tester.widget<TextField>(_key('thread_field')).controller!;

Future<void> _pump(WidgetTester tester, ChatProvider chat, Widget child,
    {Size size = const Size(390, 844)}) async {
  addTearDown(chat.dispose);
  final previous = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: child,
    size: size,
    signedInProfile: qa.qaOwner(),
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

Future<void> _resize(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  await _settle(tester);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

AppLocalizations _l10n(WidgetTester tester, Type type) =>
    AppLocalizations.of(tester.element(find.byType(type).first))!;

/// An inbox whose second conversation has a long history.
class _DeskChat extends InboxChat {
  _DeskChat() : super(rows: inboxRows());

  late final List<ChatMessage> history = <ChatMessage>[
    for (var i = 0; i < 40; i++)
      ChatMessage(
        id: 'h$i',
        conversationId: 'c2',
        senderWallet: threadOther,
        message: 'Line $i of the history',
        createdAt: DateTime(2026, 12, 1).subtract(Duration(minutes: i * 30)),
      ),
  ];

  @override
  Map<String, List<ChatMessage>> get messages => {'c2': history};

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      messages[conversationId] ?? <ChatMessage>[];

  @override
  Future<void> markMessageRead(String conversationId, String messageId) async {}

  @override
  void markMessageReadLocal(String conversationId, String messageId) {}

  @override
  Future<Conversation?> addMember(
    String conversationId,
    String memberIdentifier, {
    String? memberUserId,
    String genericGroupTitle = 'Group',
  }) async {
    final created = Conversation(id: 'c9', title: 'New circle', isGroup: true);
    rows.insert(0, created);
    notifyListeners();
    return created;
  }
}

/// A group whose thread the server takes away, or pages backwards.
class _Server extends ThreadChat {
  _Server({this.older = false})
      : super(thread: <ChatMessage>[
          for (var i = 0; i < 30; i++)
            threadMessage('m$i', 'Line $i',
                wallet: threadOther, minute: 59 - i),
        ]);

  final bool older;
  bool removed = false;
  int olderCalls = 0;

  @override
  bool takeRemovalNotice(String conversationId) {
    final told = removed;
    removed = false;
    return told;
  }

  void take() {
    removed = true;
    thread.clear();
    notifyListeners();
  }

  @override
  bool hasOlderMessages(String conversationId) => older && olderCalls == 0;

  @override
  Future<void> loadOlderMessages(String conversationId) async {
    if (!hasOlderMessages(conversationId)) return;
    olderCalls++;
    thread.addAll(<ChatMessage>[
      for (var i = 30; i < 50; i++)
        threadMessage('m$i', 'Line $i', wallet: threadOther, daysAgo: 1),
    ]);
    notifyListeners();
  }
}

class _Refused extends ThreadChat {
  int uploads = 0;

  @override
  Future<Map<String, dynamic>> uploadAttachment(
    String conversationId,
    List<int> bytes,
    String filename,
    String contentType,
  ) async {
    uploads++;
    return <String, dynamic>{'success': false, 'status': 413};
  }
}

class _Picked extends FilePicker {
  _Picked(this.path);
  final String path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult(<PlatformFile>[
        PlatformFile(name: 'note.txt', size: 2, path: path),
      ]);
}

/// The list was offline when last read; the next read succeeds.
class _BackOnline extends InboxChat {
  _BackOnline() : super(rows: inboxRows(), failure: ChatInboxFailure.offline);

  @override
  Future<void> refreshConversations() async {
    refreshCalls++;
    failure = null;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('the field keeps its focus while a message is on its way',
      (tester) async {
    final chat = ThreadChat()..sendGate = Completer<void>();
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.enterText(_key('thread_field'), 'On my way');
    final focus = FocusManager.instance.primaryFocus;
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pump();
    expect(chat.sendCalls, 1);
    expect(
        tester.widget<TextField>(_key('thread_field')).enabled, isNot(false));
    expect(FocusManager.instance.primaryFocus, same(focus));
    await tester.tap(find.byTooltip(l10n.commonSend), warnIfMissed: false);
    await tester.pump();
    expect(chat.sendCalls, 1);
    chat.sendGate!.complete();
    await _settle(tester);
    expect(FocusManager.instance.primaryFocus, same(focus));
    await _close(tester);
  });

  testWidgets('older messages load at the top and the place is kept',
      (tester) async {
    final chat = _Server(older: true);
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final list = find.byType(CustomScrollView);
    ScrollController scroll() =>
        tester.widget<CustomScrollView>(list).controller!;
    scroll().jumpTo(scroll().position.maxScrollExtent - 50);
    final before = scroll().offset;
    await _settle(tester);
    expect(chat.olderCalls, 1);
    expect(scroll().offset, closeTo(before, 1));
    await _close(tester);
  });

  testWidgets('a conversation taken away is said once', (tester) async {
    final chat = _Server();
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final l10n = _l10n(tester, ConversationScreen);
    chat.take();
    await _settle(tester);
    expect(find.text(l10n.messagesConversationRemoved), findsOneWidget);
    await _close(tester);
  });

  testWidgets('everyone in a group can leave it; one to one has no such entry',
      (tester) async {
    for (final group in <bool>[true, false]) {
      await _pump(tester, ThreadChat(),
          ConversationScreen(conversation: threadConversation(group: group)));
      final l10n = _l10n(tester, ConversationScreen);
      await tester.tap(find.byTooltip(l10n.commonMore));
      await _settle(tester);
      expect(find.text(l10n.messagesLeaveGroup),
          group ? findsOneWidget : findsNothing);
      await _close(tester);
    }
  });

  testWidgets('a refused upload is said aloud', (tester) async {
    final file = File('${Directory.systemTemp.path}/kubus_msg_note.txt')
      ..writeAsStringSync('hi');
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
    FilePicker.platform = _Picked(file.path);
    final chat = _Refused();
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(_key('thread_attach'));
    for (var i = 0; i < 20 && chat.uploads == 0; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await _settle(tester);
    expect(chat.uploads, 1);
    expect(find.text(l10n.commonActionFailedToast), findsOneWidget);
    await _close(tester);
  });

  for (final group in <bool>[true, false]) {
    testWidgets(
        'an untitled ${group ? 'group' : 'chat'} is not headed by an '
        'address', (tester) async {
      await _pump(
          tester,
          ThreadChat(),
          ConversationScreen(
            conversation: Conversation(id: 't', isGroup: group),
            preloadedMembers: const <String>[threadOther],
          ));
      final l10n = _l10n(tester, ConversationScreen);
      expect(find.textContaining('OtherW'), findsNothing);
      expect(
          find.text(group
              ? l10n.messagesFallbackGroupTitle
              : l10n.collabUnknownSender),
          findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('neither an inbox row nor a search hit shows an address',
      (tester) async {
    final chat = InboxChat(rows: <Conversation>[
      Conversation(
          id: 'x',
          memberWallets: const <String>[threadOther],
          lastMessage: 'See you.'),
    ]);
    // Wide enough for the search field.
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(900, 844));
    expect(_key('inbox_row_x'), findsOneWidget);
    expect(find.textContaining('OtherW'), findsNothing);
    await tester.enterText(_key('inbox_search'), 'otherwallet');
    await _settle(tester);
    expect(_key('inbox_row_x'), findsOneWidget);
    expect(find.textContaining('Othe…'), findsNothing);
    expect(find.textContaining('OtherW'), findsNothing);
    await _close(tester);
  });

  testWidgets('a list that was offline is read again before refusing',
      (tester) async {
    final chat = _BackOnline();
    await _pump(tester, chat, const MessagesScreen());
    final l10n = _l10n(tester, MessagesScreen);
    await tester.tap(_key('inbox_new'));
    await _settle(tester);
    expect(chat.refreshCalls, greaterThan(0));
    expect(find.text(l10n.messagesToLabel), findsOneWidget);
    await _close(tester);
  });

  testWidgets('the thread, draft, reply and place stay across the widths',
      (tester) async {
    final chat = _DeskChat();
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(1440, 900));
    final l10n = _l10n(tester, MessagesScreen);
    await tester.tap(_key('inbox_row_c2'));
    await _settle(tester);
    await tester.enterText(_key('thread_field'), 'hold on');
    await tester.longPress(find.text('Line 1 of the history'));
    await _settle(tester);
    await tester.tap(find.text(l10n.commonReply));
    await _settle(tester);
    final reply = find.textContaining(l10n.messagesReplyingToLabel(''));
    expect(reply, findsOneWidget);
    await tester.drag(
        find.descendant(
            of: _thread('c2'), matching: find.byType(CustomScrollView)),
        const Offset(0, 500));
    await _settle(tester);
    double offset() => tester
        .widget<CustomScrollView>(find.descendant(
            of: _thread('c2'), matching: find.byType(CustomScrollView)))
        .controller!
        .offset;
    final place = offset();
    expect(place, greaterThan(200));

    for (final width in <double>[1024, 1440, 1024]) {
      await _resize(tester, width);
      expect(_thread('c2'), findsOneWidget, reason: '$width');
      expect(_field(tester).text, 'hold on', reason: '$width');
      expect(reply, findsOneWidget, reason: '$width');
      expect(offset(), closeTo(place, 1), reason: '$width');
      expect(
          _key('inbox_row_c2'), width < 1200 ? findsNothing : findsOneWidget);
    }
    await tester.tap(find.byTooltip(
        MaterialLocalizations.of(tester.element(_thread('c2')))
            .backButtonTooltip));
    await _settle(tester);
    expect(_thread('c2'), findsNothing);
    expect(_key('inbox_row_c2'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('from one column to two, and a draft for each conversation',
      (tester) async {
    final chat = _DeskChat();
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(1024, 900));
    await tester.tap(_key('inbox_row_c3'));
    await _settle(tester);
    expect(_thread('c3'), findsOneWidget);
    await tester.enterText(_key('thread_field'), 'for Luka');
    await _resize(tester, 1440);
    expect(_thread('c3'), findsOneWidget);
    expect(_field(tester).text, 'for Luka');
    await tester.tap(_key('inbox_row_c5'));
    await _settle(tester);
    expect(_field(tester).text, isEmpty);
    await tester.tap(_key('inbox_row_c3'));
    await _settle(tester);
    expect(_field(tester).text, 'for Luka');
    await _close(tester);
  });

  testWidgets('a new group made from the menu opens beside the list',
      (tester) async {
    final chat = _DeskChat();
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(1440, 900));
    final l10n = _l10n(tester, MessagesScreen);
    await tester.tap(_key('inbox_row_c2'));
    await _settle(tester);
    await tester.tap(find.descendant(
        of: _thread('c2'), matching: find.byTooltip(l10n.commonMore)));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesMenuAddMember));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'ana');
    await tester.tap(find.text(l10n.commonAdd));
    await _settle(tester);
    expect(find.byType(MessagesScreen), findsOneWidget);
    expect(_thread('c9'), findsOneWidget);
    expect(_key('inbox_row_c9'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('words on their way do not come back as a draft', (tester) async {
    final chat = ThreadChat()..sendGate = Completer<void>();
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.enterText(_key('thread_field'), 'On my way');
    await tester.tap(find.byTooltip(l10n.commonSend));
    await tester.pump();
    await _close(tester);
    chat.sendGate!.complete();
    await tester.pump();
    expect(chat.draftFor('t'), isEmpty);
  });

  testWidgets('a retry the server already has sends nothing', (tester) async {
    final chat = _Delivered();
    await _pump(
        tester, chat, ConversationScreen(conversation: threadConversation()));
    final l10n = _l10n(tester, ConversationScreen);
    chat.delivered = true;
    await tester.tap(find.text(l10n.messagesNotSentRetry));
    await _settle(tester);
    expect(chat.sendCalls, 0);
    expect(find.text(l10n.messagesNotSentRetry), findsNothing);
    expect(find.text('On my way'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a conversation taken away closes what was over it',
      (tester) async {
    final chat = _Server();
    await _pump(
        tester,
        chat,
        Builder(
            builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => ConversationScreen(
                              conversation: threadConversation()))),
                  child: const Text('open'),
                )));
    await tester.tap(find.text('open'));
    await _settle(tester);
    final l10n = _l10n(tester, ConversationScreen);
    await tester.longPress(find.text('Line 3'));
    await _settle(tester);
    expect(find.text(l10n.commonReply), findsOneWidget);
    chat.take();
    await _settle(tester);
    expect(find.text(l10n.commonReply), findsNothing);
    expect(find.byType(ConversationScreen), findsNothing);
    await _close(tester);
  });

  testWidgets('a signed-in page asks for a list never read', (tester) async {
    final chat = InboxChat(rows: <Conversation>[], loading: true);
    await _pump(tester, chat, const MessagesScreen());
    expect(chat.refreshCalls, greaterThan(0));
    await _close(tester);
  });

  testWidgets('system Back closes a thread opened in the page', (tester) async {
    final chat = _DeskChat();
    await _pump(tester, chat, const MessagesScreen(),
        size: const Size(1024, 900));
    await tester.tap(_key('inbox_row_c3'));
    await _settle(tester);
    final route = ModalRoute.of(tester.element(find.byType(MessagesScreen)))!;
    // Not a refusal: the rail may still leave the page at once.
    expect(route.popDisposition, isNot(RoutePopDisposition.doNotPop));
    expect(route.willHandlePopInternally, isTrue);
    await Navigator.of(tester.element(find.byType(MessagesScreen))).maybePop();
    await _settle(tester);
    expect(_thread('c3'), findsNothing);
    expect(_key('inbox_row_c3'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('leaving names no address as the account and says what is left',
      (tester) async {
    AccountIdentity.setAccountKey(threadOther);
    addTearDown(AccountIdentity.resetForTesting);
    final chat = _Leaving();
    await _pump(tester, chat,
        ConversationScreen(conversation: threadConversation(group: true)));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byTooltip(l10n.commonMore));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesLeaveGroup));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesLeaveGroup).last);
    await _settle(tester);
    expect(chat.askedUserId ?? '', isEmpty);
    expect(find.text('The group has no owner now.'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('leaving names the account although its profile was not read',
      (tester) async {
    const account = '3f0f2a55-6a0e-4c57-9a53-3a3f3c2c9d11';
    final chat = _Leaving();
    addTearDown(chat.dispose);
    final unread = _UnreadProfile();
    addTearDown(unread.dispose);
    final previous = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: ConversationScreen(conversation: threadConversation(group: true)),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ChangeNotifierProvider<ProfileProvider>.value(value: unread),
      ],
      settle: const Duration(milliseconds: 400),
    );
    FlutterError.onError = previous;
    AccountSessionFixture.start(accountId: account);
    addTearDown(AccountSessionFixture.end);
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byTooltip(l10n.commonMore));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesLeaveGroup));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesLeaveGroup).last);
    await _settle(tester);
    expect(chat.askedUserId, account);
    await _close(tester);
  });

  testWidgets('a refused people search for a new member says so',
      (tester) async {
    BackendApiService()
        .setHttpClient(MockClient((_) async => http.Response('{}', 500)));
    addTearDown(() => BackendApiService().setHttpClient(http.Client()));
    await _pump(tester, ThreadChat(),
        ConversationScreen(conversation: threadConversation(group: true)));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byTooltip(l10n.commonMore));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesMenuAddMember));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'ana');
    await _settle(tester);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    await _close(tester);
  });

  testWidgets('an add refused for lack of an owner says so', (tester) async {
    final chat = _Ownerless();
    await _pump(tester, chat,
        ConversationScreen(conversation: threadConversation(group: true)));
    final l10n = _l10n(tester, ConversationScreen);
    await tester.tap(find.byTooltip(l10n.commonMore));
    await _settle(tester);
    await tester.tap(find.text(l10n.messagesMenuAddMember));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'ana');
    await tester.tap(find.text(l10n.commonAdd));
    await _settle(tester);
    expect(find.text('The group has no owner now.'), findsOneWidget);
    await _close(tester);
  });
}

/// Signed in, and the read of the profile failed.
class _UnreadProfile extends ProfileProvider {
  @override
  bool get isAccountArriving => false;

  @override
  bool get isAccountUnread => true;
}

/// A group this account leaves, and what the server is asked and answers.
class _Leaving extends ThreadChat {
  String? askedUserId = 'not asked';

  @override
  Future<bool> removeMember(
    String conversationId,
    String memberIdentifier, {
    String? userId,
    bool leaving = false,
  }) async {
    askedUserId = userId;
    return true;
  }
}

/// A failed row whose words the server turns out to have.
class _Delivered extends ThreadChat {
  _Delivered()
      : super(thread: <ChatMessage>[
          threadMessage('temp-1', 'On my way', wallet: '', data: {
            'sendStatus': 'failed',
            'clientTempId': 'temp-1',
          }),
        ]);

  /// Set once the row is on screen: the next read finds the server's copy.
  bool delivered = false;

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    if (delivered && thread.any((m) => m.id == 'temp-1')) {
      // What the provider does with a row the server names by its client id.
      thread
        ..clear()
        ..add(threadMessage('m1', 'On my way',
            wallet: '', data: {'clientTempId': 'temp-1'}));
      notifyListeners();
    }
    return thread;
  }
}

class _Ownerless extends ThreadChat {
  @override
  Future<Conversation?> addMember(
    String conversationId,
    String memberIdentifier, {
    String? memberUserId,
    String genericGroupTitle = 'Group',
  }) async =>
      throw ChatMemberFailure('GROUP_HAS_NO_OWNER');
}
