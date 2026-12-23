import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/widgets/messaging/message_grouping.dart';
import 'package:flutter_test/flutter_test.dart';

const String _alice = '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _bob = '0xbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

ChatMessage _message({
  String id = 'm',
  String wallet = _alice,
  DateTime? at,
}) {
  return ChatMessage(
    id: id,
    conversationId: 'c1',
    senderWallet: wallet,
    message: 'hi',
    createdAt: at ?? DateTime(2026, 10, 20, 12),
  );
}

void main() {
  group('messagesShareGroup', () {
    test('same sender within the window shares a group', () {
      final a = _message(at: DateTime(2026, 10, 20, 12));
      final b = _message(at: DateTime(2026, 10, 20, 12, 4, 59));
      expect(messagesShareGroup(a, b), isTrue);
    });

    test('exactly the window boundary still shares a group', () {
      final a = _message(at: DateTime(2026, 10, 20, 12));
      final b = _message(
        at: DateTime(2026, 10, 20, 12).add(kMessageGroupWindow),
      );
      expect(messagesShareGroup(a, b), isTrue);
    });

    test('walletless messages group by sender account, not by empty wallet',
        () {
      ChatMessage walletless(String userId, DateTime at) => ChatMessage(
            id: 'w-$userId-${at.millisecondsSinceEpoch}',
            conversationId: 'c1',
            senderWallet: '',
            senderUserId: userId,
            message: 'hi',
            createdAt: at,
          );
      final at = DateTime(2026, 10, 20, 12);
      expect(
        messagesShareGroup(
          walletless('user-a', at),
          walletless('user-a', at.add(const Duration(seconds: 30))),
        ),
        isTrue,
      );
      expect(
        messagesShareGroup(walletless('user-a', at), walletless('user-b', at)),
        isFalse,
      );
    });

    test('a gap beyond the window breaks the group', () {
      final a = _message(at: DateTime(2026, 10, 20, 12));
      final b = _message(at: DateTime(2026, 10, 20, 12, 5, 1));
      expect(messagesShareGroup(a, b), isFalse);
    });

    test('is symmetric in argument order', () {
      final a = _message(at: DateTime(2026, 10, 20, 12));
      final b = _message(at: DateTime(2026, 10, 20, 12, 2));
      expect(messagesShareGroup(a, b), messagesShareGroup(b, a));
    });

    test('different senders never share a group', () {
      final a = _message(wallet: _alice);
      final b = _message(wallet: _bob);
      expect(messagesShareGroup(a, b), isFalse);
    });

    test('wallet comparison ignores letter case', () {
      final a = _message(wallet: _alice);
      final b = _message(wallet: _alice.toUpperCase().replaceFirst('0X', '0x'));
      expect(messagesShareGroup(a, b), isTrue);
    });

    test('messages without any sender identity never group', () {
      final a = _message(wallet: '');
      final b = _message(wallet: '');
      expect(messagesShareGroup(a, b), isFalse);
    });
  });
}
