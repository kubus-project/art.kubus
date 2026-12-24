import 'dart:ui' show Rect;

import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:flutter_test/flutter_test.dart';

const _me = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';
const _other = '0b9e8d7c-6a5b-4c3d-9e2f-1a2b3c4d5e6f';
const _myWallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
const _otherWallet = '9wHbF2e8q1Lm5VxT3rZ7cKpN4aYdGsUoJ6EhQvB1WmRj';

ChatMessage _message(
  String id, {
  String? senderUserId,
  String? senderWallet,
  bool readByCurrent = false,
  String conversationId = 'conversation-1',
}) {
  return ChatMessage.fromJson(<String, dynamic>{
    'id': id,
    'conversation_id': conversationId,
    'sender_user_id': senderUserId,
    'sender_wallet': senderWallet,
    'message': 'hello',
    'created_at': '2026-11-15T10:00:00Z',
    'read_by_current': readByCurrent,
  });
}

void main() {
  group('read receipts for a walletless reader', () {
    test('marks other accounts messages, never its own or an already read one',
        () {
      final ids = readReceiptCandidateIds(
        <ChatMessage>[
          _message('own', senderUserId: _me),
          _message('theirs', senderUserId: _other),
          _message('read', senderUserId: _other, readByCurrent: true),
        ],
        accountId: _me,
        wallet: '',
      );

      expect(ids, <String>['theirs']);
    });

    test('a session with neither a wallet nor an account id marks nothing', () {
      final ids = readReceiptCandidateIds(
        <ChatMessage>[_message('theirs', senderUserId: _other)],
        accountId: '',
        wallet: '',
      );

      expect(ids, isEmpty);
    });
  });

  group('read receipts for a wallet reader', () {
    test('marks other wallets messages and never its own wallet message', () {
      final ids = readReceiptCandidateIds(
        <ChatMessage>[
          _message('own', senderWallet: _myWallet),
          _message('theirs', senderWallet: _otherWallet),
        ],
        accountId: '',
        wallet: _myWallet,
      );

      expect(ids, <String>['theirs']);
    });
  });

  test('only rows intersecting the actual thread viewport are marked', () {
    final visible = _message('visible', senderUserId: _other);
    final partial = _message('partial', senderUserId: _other);
    final above = _message('above', senderUserId: _other);
    final below = _message('below', senderUserId: _other);
    final staleConversation = _message(
      'stale',
      senderUserId: _other,
      conversationId: 'earlier-conversation',
    );

    expect(
      visibleReadReceiptCandidateIds(
        <ChatMessage>[visible, partial, above, below, staleConversation],
        messageRects: <String, Rect>{
          'visible': const Rect.fromLTWH(20, 120, 80, 40),
          'partial': const Rect.fromLTWH(20, 90, 80, 30),
          'above': const Rect.fromLTWH(20, 60, 80, 30),
          'below': const Rect.fromLTWH(20, 300, 80, 30),
          'stale': const Rect.fromLTWH(20, 120, 80, 40),
        },
        viewportRect: const Rect.fromLTWH(10, 100, 200, 200),
        conversationId: 'conversation-1',
        activeConversationId: 'conversation-1',
        routeIsVisible: true,
        accountId: _me,
        wallet: '',
      ),
      <String>['visible', 'partial'],
    );
  });

  test('covered routes and earlier conversation selections mark nothing', () {
    final message = _message('message', senderUserId: _other);
    final rects = <String, Rect>{
      'message': const Rect.fromLTWH(20, 120, 80, 40),
    };

    expect(
      visibleReadReceiptCandidateIds(
        <ChatMessage>[message],
        messageRects: rects,
        viewportRect: const Rect.fromLTWH(10, 100, 200, 200),
        conversationId: 'conversation-1',
        activeConversationId: 'conversation-1',
        routeIsVisible: false,
        accountId: _me,
        wallet: '',
      ),
      isEmpty,
    );
    expect(
      visibleReadReceiptCandidateIds(
        <ChatMessage>[message],
        messageRects: rects,
        viewportRect: const Rect.fromLTWH(10, 100, 200, 200),
        conversationId: 'conversation-1',
        activeConversationId: 'conversation-2',
        routeIsVisible: true,
        accountId: _me,
        wallet: '',
      ),
      isEmpty,
    );
  });
}
