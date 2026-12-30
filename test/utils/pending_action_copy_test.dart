import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/utils/pending_action_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formActions = <PendingActionType>[
    PendingActionType.comment,
    PendingActionType.contribute,
    PendingActionType.supportContact,
    PendingActionType.supportBug,
    PendingActionType.supportReply,
  ];
  const entryActions = <PendingActionType>[
    PendingActionType.claimInstitution,
    PendingActionType.claimMarker,
    PendingActionType.addMarker,
  ];

  for (final locale in ['en', 'sl']) {
    for (final action in formActions) {
      test('$locale $action says the form is ready, not sent', () {
        final ready = PendingActionCopy.ready(locale, action)!;
        final waiting = PendingActionCopy.afterEmail(locale, action)!;

        expect(ready, contains(locale == 'en' ? 'now.' : 'Zdaj'));
        expect(waiting,
            contains(locale == 'en' ? 'After you confirm' : 'Ko potrdiš'));
        expect(ready.toLowerCase(), isNot(contains('sent')));
        expect(ready.toLowerCase(), isNot(contains('poslan')));
        expect(waiting.toLowerCase(), isNot(contains('sent')));
        expect(waiting.toLowerCase(), isNot(contains('poslan')));
      });
    }

    for (final action in entryActions) {
      test('$locale $action says its form opens after e-mail confirmation', () {
        final waiting = PendingActionCopy.afterEmail(locale, action)!;
        expect(
          waiting.toLowerCase(),
          contains(locale == 'en' ? 'form' : 'obrazec'),
        );
        expect(waiting.toLowerCase(), isNot(contains('sent')));
        expect(waiting.toLowerCase(), isNot(contains('poslan')));
      });
    }
  }

  test('save, like and follow keep the generic e-mail wait sentence', () {
    for (final action in const [
      PendingActionType.save,
      PendingActionType.like,
      PendingActionType.follow,
    ]) {
      expect(PendingActionCopy.ready('en', action), isNull);
      expect(PendingActionCopy.afterEmail('en', action), isNull);
    }
  });

  test(
      'the method picker line works before e‑mail, Google, or wallet is chosen',
      () {
    const lines = <String, String>{
      'en': 'What you started is kept. Create an account or sign in to go on.',
      'sl': 'Nič se ne izgubi. Ustvari račun ali se prijavi in nadaljuj.',
    };
    for (final entry in lines.entries) {
      final line = PendingActionCopy.accountStep(
        localeName: entry.key,
        actionType: PendingActionType.comment,
        status: PendingActionStatus.captured,
        beforeMethodLine: entry.value,
        emailWaitLine: 'After you confirm your e‑mail, continue.',
      );
      expect(line, entry.value);
      final lowered = line.toLowerCase();
      expect(lowered, isNot(contains('e‑mail')));
      expect(lowered, isNot(contains('e‑naslov')));
      expect(lowered, isNot(contains('confirm')));
      expect(lowered, isNot(contains('potrdi')));
    }
  });

  test('the account page says e-mail only while its action waits for e-mail',
      () {
    final captured = PendingActionCopy.accountStep(
      localeName: 'en',
      actionType: PendingActionType.comment,
      status: PendingActionStatus.captured,
      beforeMethodLine:
          'What you started is kept. Create an account or sign in to go on.',
      emailWaitLine: 'After you confirm your e‑mail, continue.',
    );
    expect(
      captured,
      'What you started is kept. Create an account or sign in to go on.',
    );
    expect(captured, isNot(contains('e‑mail')));

    final waitingForEmail = PendingActionCopy.accountStep(
      localeName: 'en',
      actionType: PendingActionType.comment,
      status: PendingActionStatus.waitingForEmail,
      beforeMethodLine:
          'What you started is kept. Create an account or sign in to go on.',
      emailWaitLine: 'Generic e‑mail wait.',
    );
    expect(
      waitingForEmail,
      'After you confirm your e‑mail, you can send your comment.',
    );
    final genericWaitingForEmail = PendingActionCopy.accountStep(
      localeName: 'en',
      actionType: PendingActionType.save,
      status: PendingActionStatus.waitingForEmail,
      beforeMethodLine:
          'What you started is kept. Create an account or sign in to go on.',
      emailWaitLine: 'After you confirm your e‑mail, we finish saving it.',
    );
    expect(genericWaitingForEmail, contains('confirm your e‑mail'));
  });
}
