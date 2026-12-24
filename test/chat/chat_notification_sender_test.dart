import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/services/push_notification_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

ChatMessage _from({String? name, String? username}) => ChatMessage(
      id: 'm1',
      conversationId: 'c',
      senderWallet: _wallet,
      senderDisplayName: name,
      senderUsername: username,
      message: 'Hello',
      createdAt: DateTime(2026, 12),
    );

void main() {
  test('an alert never names a sender by address characters', () {
    String sender(ChatMessage message, [String? known]) =>
        ChatProvider.notificationSenderName(message, known);
    expect(sender(_from()), isEmpty);
    expect(sender(_from(), '${_wallet.substring(0, 10)}...'), isEmpty);
    expect(sender(_from(name: _wallet)), isEmpty);
    expect(sender(_from(name: ' ', username: 'ana')), 'ana');
    expect(sender(_from(), 'Ana'), 'Ana');
  });

  test('an alert with no known name says only New message', () async {
    for (final (code, text) in <(String, String)>[
      ('en', 'New message'),
      ('sl', 'Novo sporočilo'),
    ]) {
      final l10n = await AppLocalizations.delegate.load(Locale(code));
      expect(PushNotificationService.directMessageTitle(l10n, ''), text);
    }
  });
}
