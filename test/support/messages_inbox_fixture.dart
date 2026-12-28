import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';

/// A chat provider that shows exactly the given list and state, and counts what
/// the inbox asks of it. Nothing here reaches the network.
class InboxChat extends ChatProvider {
  InboxChat({
    List<Conversation>? rows,
    Map<String, int>? unread,
    this.loading = false,
    this.failure,
  })  : rows = rows ?? <Conversation>[],
        unread = unread ?? <String, int>{};

  final List<Conversation> rows;
  final Map<String, int> unread;
  bool loading;
  ChatInboxFailure? failure;
  int refreshCalls = 0;

  @override
  List<Conversation> get conversations => rows;

  @override
  Map<String, int> get unreadCounts => unread;

  @override
  bool get isLoadingConversations => loading;

  @override
  ChatInboxFailure? get conversationsFailure => failure;

  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<void> refreshConversations() async {
    refreshCalls++;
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

/// Synthetic conversations; no real person or place. They are dated from today
/// so that the list shows an hour, a weekday, a day of the year and an older
/// date.
List<Conversation> inboxRows() {
  final now = DateTime.now();
  DateTime ago(int days, [int hour = 10, int minute = 24]) =>
      DateTime(now.year, now.month, now.day - days, hour, minute);
  return <Conversation>[
    _row('c1', 'Gallery Sample', 'Friday at 19:30 works.', ago(0)),
    _row('c2', 'Ana Example', 'Photo attached', ago(0, 9, 2)),
    _row('c3', 'Luka Sample', 'See you there.', ago(1)),
    _row('c4', 'Atelier', 'Maja: Room booked.', ago(3), group: true),
    _row('c5', 'Maja Example', 'Thank you!', ago(5)),
    _row('c6', 'River notes', 'Can we meet?', ago(20)),
    _row(
        'c7',
        'A very long conversation name that does not fit on one line at all',
        'And a very long last message that has to end somewhere on its line',
        DateTime(now.year - 1, 11, 4, 12)),
  ];
}

Conversation _row(String id, String title, String last, DateTime at,
        {bool group = false}) =>
    Conversation(
      id: id,
      title: title,
      isGroup: group,
      lastMessage: last,
      lastMessageAt: at,
    );
