import 'dart:async';

import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';

/// A chat provider with one conversation's messages and nothing behind it.
class ThreadChat extends ChatProvider {
  ThreadChat({List<ChatMessage>? thread, this.failSend = false})
      : thread = thread ?? <ChatMessage>[];

  final List<ChatMessage> thread;
  final bool failSend;
  final List<String> reactions = <String>[];
  String? repliedTo;
  int sendCalls = 0;

  /// Holds a send open so a second tap can be tried.
  Completer<void>? sendGate;

  @override
  Map<String, List<ChatMessage>> get messages => {'t': thread};

  void arrive(ChatMessage message) {
    thread.add(message);
    notifyListeners();
  }

  void replace(ChatMessage message) {
    thread[thread.indexWhere((m) => m.id == message.id)] = message;
    notifyListeners();
  }

  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async => thread;

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[];

  @override
  Future<void> openConversation(String conversationId) async {}

  @override
  Future<void> closeConversation([String? conversationId]) async {}

  @override
  Future<void> markMessageRead(String conversationId, String messageId) async {}

  @override
  void markMessageReadLocal(String conversationId, String messageId) {}

  @override
  Future<void> toggleReaction(
      String conversationId, String messageId, String emoji) async {
    reactions.add('$messageId $emoji');
  }

  @override
  Future<void> sendMessage(
    String conversationId,
    String message, {
    Map<String, dynamic>? data,
    String? replyToId,
  }) async {
    sendCalls++;
    repliedTo = replyToId;
    await sendGate?.future;
    if (!failSend) return;
    arrive(ChatMessage(
      id: 'temp-$sendCalls',
      conversationId: conversationId,
      senderWallet: '',
      message: message,
      data: <String, dynamic>{'sendStatus': 'failed', 'replyToId': replyToId},
      createdAt: DateTime.now(),
    ));
    throw StateError('delivery could not be confirmed');
  }

  @override
  void discardFailedMessage(String conversationId, String messageId) {
    thread.removeWhere((m) => m.id == messageId);
    notifyListeners();
  }
}

const threadOther = 'OtherWallet1111111111111111111111111111111';

Conversation threadConversation({bool group = false}) => Conversation(
      id: 't',
      title: group ? 'Atelier' : 'Gallery Sample',
      isGroup: group,
      memberCount: group ? 4 : 2,
    );

/// Synthetic messages of yesterday and today; [mine] is the viewer's wallet.
ChatMessage threadMessage(
  String id,
  String text, {
  required String wallet,
  bool named = true,
  String? senderName,
  int daysAgo = 0,
  int minute = 24,
  List<MessageReaction> reactions = const [],
  List<Map<String, dynamic>> readers = const <Map<String, dynamic>>[],
  MessageReply? replyTo,
  Map<String, dynamic>? data,
}) {
  final now = DateTime.now();
  return ChatMessage(
    id: id,
    conversationId: 't',
    senderWallet: wallet,
    senderDisplayName: senderName ??
        (!named
            ? null
            : wallet == threadOther
                ? 'Gallery Sample'
                : 'Me'),
    message: text,
    createdAt: DateTime(now.year, now.month, now.day - daysAgo, 0, minute),
    reactions: reactions,
    readers: readers,
    replyTo: replyTo,
    data: data,
  );
}

List<ChatMessage> threadExchange(String mine) => <ChatMessage>[
      threadMessage('m1', 'Is there time for a short talk?',
          wallet: mine, daysAgo: 1, minute: 1),
      threadMessage('m2', 'Yes. Ten minutes?',
          wallet: threadOther, daysAgo: 1, minute: 9),
      threadMessage('m3', 'What time should I arrive?',
          wallet: mine, minute: 2),
      threadMessage('m4', 'Friday at 19:30 works.',
          wallet: threadOther, minute: 10),
    ];
