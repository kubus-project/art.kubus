import 'dart:convert';

import '../utils/wallet_utils.dart';

class MessageReply {
  final String messageId;
  final String senderWallet;
  final String? senderUserId;
  final String? senderDisplayName;
  final String? message;

  const MessageReply({
    required this.messageId,
    required this.senderWallet,
    this.senderUserId,
    this.senderDisplayName,
    this.message,
  });

  factory MessageReply.fromJson(Map<String, dynamic> j) {
    return MessageReply(
      messageId:
          (j['messageId'] ?? j['message_id'] ?? j['id'] ?? '').toString(),
      senderWallet:
          (j['senderWallet'] ?? j['sender_wallet'] ?? j['wallet'] ?? '')
              .toString(),
      senderUserId: _optionalText(j['senderUserId'] ?? j['sender_user_id']),
      senderDisplayName: j['senderDisplayName'] as String? ??
          j['sender_display_name'] as String?,
      message: j['message'] as String?,
    );
  }
}

class MessageReaction {
  final String emoji;
  final int count;
  final List<String> reactors;

  const MessageReaction({
    required this.emoji,
    required this.count,
    required this.reactors,
  });

  factory MessageReaction.fromJson(Map<String, dynamic> j) {
    final emoji = (j['emoji'] ?? '').toString();
    final countValue = j['count'];
    final int count = countValue is int
        ? countValue
        : int.tryParse(countValue?.toString() ?? '0') ?? 0;
    List<String> reactors = const [];
    final rawReactors = j['reactors'];
    if (rawReactors is List) {
      reactors = rawReactors
          .map((e) => e?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return MessageReaction(emoji: emoji, count: count, reactors: reactors);
  }

  /// Whether the signed-in account is among the reactors. A reactor is stored
  /// as the account's wallet when it has one and as its account id otherwise,
  /// so either [accountId] or [wallet] may match. Absent values never match.
  bool isReactedBy({String? accountId, String? wallet}) => reactors.any(
      (reactor) => _isReactorOf(reactor, accountId: accountId, wallet: wallet));

  /// The reactors other than the given account, for removing its reaction.
  List<String> reactorsExcept({String? accountId, String? wallet}) => reactors
      .where((reactor) =>
          !_isReactorOf(reactor, accountId: accountId, wallet: wallet))
      .toList(growable: false);
}

bool _isReactorOf(String reactor, {String? accountId, String? wallet}) {
  final me = _accountIdOrNull(accountId);
  if (me != null && _accountIdOrNull(reactor) == me) return true;
  final myWallet = _canonicalWallet(wallet);
  return myWallet.isNotEmpty && _canonicalWallet(reactor) == myWallet;
}

class ChatMessage {
  static const _renderableDataKeys = <String>[
    'message',
    'messageText',
    'text',
    'content',
    'body',
    'caption',
    'attachment',
    'attachments',
    'media',
    'image',
    'imageUrl',
    'file',
    'fileUrl',
    'url',
  ];

  final String id;
  final String conversationId;
  final String senderWallet;
  final String? senderUserId;
  final String? senderUsername;
  final String? senderDisplayName;
  final String? senderAvatar;
  final String message;
  final Map<String, dynamic>? data;
  final MessageReply? replyTo;
  final List<MessageReaction> reactions;
  final int readersCount;
  final bool readByCurrent;
  final List<Map<String, dynamic>> readers;
  final DateTime createdAt;

  static bool hasRenderableData(Map<String, dynamic>? payload) {
    if (payload == null || payload.isEmpty) return false;
    for (final key in _renderableDataKeys) {
      final value = payload[key];
      if (value == null) continue;
      if (value is String && value.trim().isEmpty) continue;
      if (value is List && value.isEmpty) continue;
      if (value is Map && value.isEmpty) continue;
      return true;
    }
    return false;
  }

  bool get hasRenderableContent =>
      message.trim().isNotEmpty || hasRenderableData(data);

  bool get isRenderable => hasRenderableContent || replyTo != null;

  ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderWallet,
    this.senderUserId,
    this.senderUsername,
    this.senderDisplayName,
    this.senderAvatar,
    required this.message,
    this.data,
    this.replyTo,
    this.reactions = const [],
    this.readersCount = 0,
    this.readByCurrent = false,
    this.readers = const [],
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    // Normalize `data` field which may come as a JSON string or a Map
    Map<String, dynamic>? data;
    try {
      final rawData = j['data'];
      if (rawData == null) {
        data = null;
      } else if (rawData is String) {
        try {
          final parsed = rawData.isNotEmpty
              ? (jsonDecode(rawData) as Map<String, dynamic>?)
              : null;
          data = parsed;
        } catch (_) {
          data = null;
        }
      } else if (rawData is Map) {
        data = Map<String, dynamic>.from(rawData);
      } else {
        data = null;
      }
    } catch (_) {
      data = null;
    }

    // Normalize readers list into List<Map<String,dynamic>>
    List<Map<String, dynamic>> readersList = [];
    try {
      final rawReaders = j['readers'] ?? j['readers_list'];
      if (rawReaders == null) {
        readersList = [];
      } else if (rawReaders is String) {
        try {
          final parsed = jsonDecode(rawReaders) as List<dynamic>;
          readersList = parsed
              .map((e) =>
                  e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{})
              .toList();
        } catch (_) {
          readersList = [];
        }
      } else if (rawReaders is List) {
        readersList = rawReaders
            .map((e) =>
                e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{})
            .toList();
      } else {
        readersList = [];
      }
    } catch (_) {
      readersList = [];
    }

    // Parse createdAt robustly
    DateTime createdAt;
    try {
      final rawCreated = j['created_at'] ?? j['createdAt'];
      if (rawCreated == null) {
        createdAt = DateTime.now();
      } else if (rawCreated is DateTime) {
        createdAt = rawCreated;
      } else {
        createdAt = DateTime.parse(rawCreated.toString());
      }
    } catch (_) {
      createdAt = DateTime.now();
    }

    // Parse reply preview if present
    MessageReply? replyTo;
    try {
      final rawReply = j['replyTo'] ??
          j['reply_to'] ??
          j['replyPreview'] ??
          j['reply_preview'];
      if (rawReply is Map) {
        replyTo = MessageReply.fromJson(Map<String, dynamic>.from(rawReply));
      } else if (rawReply is String && rawReply.isNotEmpty) {
        final parsed = jsonDecode(rawReply);
        if (parsed is Map<String, dynamic>) {
          replyTo = MessageReply.fromJson(parsed);
        }
      }
    } catch (_) {
      replyTo = null;
    }

    // Normalize reactions into strongly typed list
    List<MessageReaction> reactionList = const [];
    try {
      final rawReactions = j['reactions'];
      if (rawReactions is List) {
        reactionList = rawReactions
            .whereType<Map>()
            .map((e) => MessageReaction.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } else if (rawReactions is String && rawReactions.isNotEmpty) {
        final parsed = jsonDecode(rawReactions);
        if (parsed is List) {
          reactionList = parsed
              .whereType<Map>()
              .map(
                  (e) => MessageReaction.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (_) {
      reactionList = const [];
    }

    // Ensure id is present and fallback to a synthetic id if not
    final rawId = j['id'] ??
        j['message_id'] ??
        j['messageId'] ??
        j['uuid'] ??
        j['tempId'];
    final idStr = (rawId != null)
        ? rawId.toString()
        : DateTime.now().millisecondsSinceEpoch.toString();
    return ChatMessage(
      id: idStr,
      conversationId: (j['conversation_id'] as String?) ??
          (j['conversationId'] as String? ?? ''),
      senderWallet: (j['sender_wallet'] ??
              j['senderWallet'] ??
              j['wallet'] ??
              j['from']) as String? ??
          '',
      senderUserId: _optionalText(j['sender_user_id'] ?? j['senderUserId']),
      senderUsername: (j['username'] ??
          j['sender_username'] ??
          j['senderUsername']) as String?,
      senderDisplayName: (j['display_name'] ??
          j['sender_display_name'] ??
          j['senderDisplayName']) as String?,
      senderAvatar:
          (j['avatar_url'] ?? j['avatar'] ?? j['senderAvatar']) as String?,
      message: _extractMessageText(j),
      data: data,
      replyTo: replyTo,
      reactions: reactionList,
      readersCount: (j['readers_count'] ?? j['readersCount']) is int
          ? (j['readers_count'] ?? j['readersCount']) as int
          : int.tryParse(
                  (j['readers_count'] ?? j['readersCount'])?.toString() ??
                      '0') ??
              0,
      readByCurrent: (j['read_by_current'] ?? j['readByCurrent']) == true,
      readers: readersList,
      createdAt: createdAt,
    );
  }

  /// Whether the signed-in account sent this message. [accountId] is the
  /// signed-in account's id (ProfileProvider.currentUser). Decided by
  /// [isSameAccountActor]: the account id when both sides have one, else the
  /// wallet. Absent values never match, so two walletless senders are never
  /// each other's messages.
  bool isSentBy({String? accountId, String? wallet}) => isSameAccountActor(
        userId: senderUserId,
        wallet: senderWallet,
        otherUserId: accountId,
        otherWallet: wallet,
      );

  ChatMessage copyWith({
    String? message,
    Map<String, dynamic>? data,
    MessageReply? replyTo,
    List<MessageReaction>? reactions,
    int? readersCount,
    bool? readByCurrent,
    List<Map<String, dynamic>>? readers,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderWallet: senderWallet,
      senderUserId: senderUserId,
      senderUsername: senderUsername,
      senderDisplayName: senderDisplayName,
      senderAvatar: senderAvatar,
      message: message ?? this.message,
      data: data ?? this.data,
      replyTo: replyTo ?? this.replyTo,
      reactions: reactions ?? this.reactions,
      readersCount: readersCount ?? this.readersCount,
      readByCurrent: readByCurrent ?? this.readByCurrent,
      readers: readers ?? this.readers,
      createdAt: createdAt,
    );
  }
}

/// Trimmed text, or null when the value is absent or blank.
String? _optionalText(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// A canonical account id, or null when blank or wallet-shaped. A legacy token
/// with no id claim reports its wallet as the account key; that is a wallet,
/// not an account id, so it never decides an identity by itself.
String? _accountIdOrNull(String? value) {
  final raw = (value ?? '').trim();
  if (raw.isEmpty) return null;
  if (WalletUtils.looksLikeWalletAddress(raw) ||
      RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(raw)) {
    return null;
  }
  return raw.toLowerCase();
}

/// Whether two identities name the same account. When both sides carry an
/// account id, only the ids decide. Otherwise the wallets decide, as they do
/// for legacy payloads and tokens. Blank values never match.
bool isSameAccountActor({
  String? userId,
  String? wallet,
  String? otherUserId,
  String? otherWallet,
}) {
  final id = _accountIdOrNull(userId);
  final otherId = _accountIdOrNull(otherUserId);
  if (id != null && otherId != null) return id == otherId;
  final actorWallet = _canonicalWallet(wallet);
  final myWallet = _canonicalWallet(otherWallet);
  return actorWallet.isNotEmpty &&
      myWallet.isNotEmpty &&
      actorWallet == myWallet;
}

String? _readerText(Map<String, dynamic> entry, List<String> keys) {
  for (final key in keys) {
    final text = _optionalText(entry[key]);
    if (text != null) return text;
  }
  return null;
}

/// Whether a read receipt (a reader entry with `user_id` and/or
/// `wallet_address`, as ChatMessage.readers carries) names the given account.
bool isReaderEntryOf(
  Map<String, dynamic> entry, {
  String? accountId,
  String? wallet,
}) {
  final userId = _readerText(entry, const ['user_id', 'userId']);
  final entryWallet = _readerText(entry, const ['wallet_address', 'wallet']);
  if (userId == null && entryWallet == null) return false;
  return isSameAccountActor(
    userId: userId,
    wallet: entryWallet,
    otherUserId: accountId,
    otherWallet: wallet,
  );
}

/// Whether a read receipt was left by someone other than the message's
/// sender. A receipt with no identity counts for nothing.
bool isReceiptFromOtherThanSender(
  Map<String, dynamic> entry, {
  String? senderUserId,
  String? senderWallet,
}) {
  final userId = _readerText(entry, const ['user_id', 'userId']);
  final entryWallet = _readerText(entry, const ['wallet_address', 'wallet']);
  if (userId == null && entryWallet == null) return false;
  return !isReaderEntryOf(
    entry,
    accountId: senderUserId,
    wallet: senderWallet,
  );
}

/// Whether any of [readers] was left by someone other than the sender.
bool hasReceiptFromOtherThanSender(
  List<Map<String, dynamic>> readers, {
  String? senderUserId,
  String? senderWallet,
}) =>
    readers.any((entry) => isReceiptFromOtherThanSender(
          entry,
          senderUserId: senderUserId,
          senderWallet: senderWallet,
        ));

/// Wallets compare exactly after trimming. Blank is absent.
String _canonicalWallet(String? value) => WalletUtils.canonical(value);

String _extractMessageText(Map<String, dynamic> j) {
  for (final key in const [
    'message',
    'messageText',
    'text',
    'content',
    'body',
    'caption',
  ]) {
    final value = j[key];
    if (value == null) continue;
    final text = value.toString().trim();
    if (text.isNotEmpty) return text;
  }

  final rawData = j['data'];
  if (rawData is Map) {
    for (final key in const [
      'message',
      'messageText',
      'text',
      'content',
      'body',
      'caption',
    ]) {
      final value = rawData[key];
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
  }

  final rawPayload = j['payload'];
  if (rawPayload is Map) {
    for (final key in const [
      'message',
      'messageText',
      'text',
      'content',
      'body',
      'caption',
    ]) {
      final value = rawPayload[key];
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
  }

  return '';
}
