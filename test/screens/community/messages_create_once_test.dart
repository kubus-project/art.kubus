import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;

class _CreateOnceChat extends ChatProvider {
  // The list has been read: it is empty, not loading.
  @override
  bool get isLoadingConversations => false;

  /// The list was read and is empty.
  @override
  ChatInboxFailure? get conversationsFailure => null;

  final Completer<ConversationCreateOutcome> createGate =
      Completer<ConversationCreateOutcome>();
  int createOutcomeCalls = 0;
  int legacyCreateCalls = 0;
  int avatarUploadCalls = 0;
  final List<String> avatarConversationIds = <String>[];

  final Conversation created =
      Conversation(id: 'created-conversation', title: 'Studio visit');

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) {
    createOutcomeCalls++;
    return createGate.future;
  }

  @override
  Future<Conversation?> createConversation(
    String title,
    bool isGroup,
    List<String> members,
  ) async {
    legacyCreateCalls++;
    return created;
  }

  @override
  Future<Map<String, dynamic>> uploadConversationAvatar(
    String conversationId,
    List<int> bytes,
    String filename,
    String contentType,
  ) async {
    avatarUploadCalls++;
    avatarConversationIds.add(conversationId);
    if (avatarUploadCalls == 1) throw StateError('temporary upload failure');
    return <String, dynamic>{'success': true};
  }

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async =>
      <ChatMessage>[];

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[];

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> closeConversation([String? conversationId]) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the dialog submits once and returns the created conversation',
      (tester) async {
    final chat = _CreateOnceChat();
    addTearDown(chat.dispose);
    await pumpProductSurface(
      tester,
      child: const MessagesScreen(),
      size: const Size(390, 844),
      signedInProfile: qa.qaOwner(),
      extraProviders: <SingleChildWidget>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      settle: const Duration(milliseconds: 300),
    );

    final context = tester.element(find.byType(MessagesScreen));
    final l10n = AppLocalizations.of(context)!;
    await tester.tap(find.text(l10n.desktopCommunityNewMessageTitle).first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new_members')), 'ana');
    await tester.pump();
    final createButton = find.text(l10n.messagesStartConversation);
    expect(createButton, findsOneWidget);
    await tester.tap(createButton);
    await tester.pump();
    await tester.tap(createButton);
    await tester.pump();
    expect(chat.createOutcomeCalls, 1);

    chat.createGate.complete(
      ConversationCreateOutcome(conversation: chat.created),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(chat.legacyCreateCalls, 0);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ConversationScreen &&
            widget.conversation.id == chat.created.id,
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 200));
  });

  test('a failed avatar upload retries the same created conversation id',
      () async {
    final chat = _CreateOnceChat();
    addTearDown(chat.dispose);

    final uploaded = await uploadCreatedConversationAvatarWithRetry(
      chatProvider: chat,
      conversationId: chat.created.id,
      bytes: <int>[1, 2, 3],
      filename: 'group.png',
      contentType: 'image/png',
    );

    expect(uploaded, isTrue);
    expect(chat.avatarUploadCalls, 2);
    expect(chat.avatarConversationIds, <String>[
      chat.created.id,
      chat.created.id,
    ]);
    expect(chat.createOutcomeCalls, 0);
    expect(chat.legacyCreateCalls, 0);
  });
}
