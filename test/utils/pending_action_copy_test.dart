import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/pending_action_intent.dart';
import 'package:art_kubus/utils/pending_action_copy.dart';
import 'package:flutter_test/flutter_test.dart';

PendingActionIntent _intent(
  PendingActionType type, {
  PendingActionStatus status = PendingActionStatus.captured,
}) =>
    PendingActionIntent(
      actionType: type,
      targetType: PendingActionTargetType.artwork,
      targetId: 'work-1',
      returnRoute: '/',
      sourceScreen: 'test',
      createdAtUtc: DateTime.utc(2027, 1, 2),
      status: status,
    );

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

  for (final l10n in [AppLocalizationsEn(), AppLocalizationsSl()]) {
    final locale = l10n.localeName;
    for (final action in formActions) {
      test('$locale $action says the form is ready, not sent', () {
        final ready = PendingActionCopy.ready(l10n, action)!;
        final waiting = PendingActionCopy.afterEmail(l10n, action)!;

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
        final waiting = PendingActionCopy.afterEmail(l10n, action)!;
        expect(
          waiting.toLowerCase(),
          contains(locale == 'en' ? 'form' : 'obrazec'),
        );
        expect(waiting.toLowerCase(), isNot(contains('sent')));
        expect(waiting.toLowerCase(), isNot(contains('poslan')));
      });
    }

    test('$locale: no method is named before e-mail, Google or wallet', () {
      final line = PendingActionCopy.accountStep(
        l10n,
        _intent(PendingActionType.comment),
        emailWaitLine: 'After you confirm your e‑mail, continue.',
      );
      expect(line, l10n.introActionBeforeMethod);
      final lowered = line.toLowerCase();
      expect(lowered, isNot(contains('e‑mail')));
      expect(lowered, isNot(contains('e‑naslov')));
      expect(lowered, isNot(contains('confirm')));
      expect(lowered, isNot(contains('potrdi')));
    });
  }

  test('both claim actions say the claim form opens', () {
    for (final (l10n, sentence) in [
      (
        AppLocalizationsEn(),
        'After you confirm your e‑mail, the claim form opens.',
      ),
      (
        AppLocalizationsSl(),
        'Ko potrdiš e‑pošto, se odpre obrazec za prevzem.'
      ),
    ]) {
      for (final action in const [
        PendingActionType.claimInstitution,
        PendingActionType.claimMarker,
      ]) {
        expect(PendingActionCopy.afterEmail(l10n, action), sentence);
      }
    }
  });

  test('save, like and follow keep the generic e-mail wait sentence', () {
    final l10n = AppLocalizationsEn();
    for (final action in const [
      PendingActionType.save,
      PendingActionType.like,
      PendingActionType.follow,
    ]) {
      expect(PendingActionCopy.ready(l10n, action), isNull);
      expect(PendingActionCopy.afterEmail(l10n, action), isNull);
      expect(
        PendingActionCopy.accountStep(
          l10n,
          _intent(action, status: PendingActionStatus.waitingForEmail),
          emailWaitLine: 'After you confirm your e‑mail, we finish saving it.',
        ),
        'After you confirm your e‑mail, we finish saving it.',
      );
    }
  });

  test('the account page says e-mail once its action waits for e-mail', () {
    expect(
      PendingActionCopy.accountStep(
        AppLocalizationsEn(),
        _intent(
          PendingActionType.comment,
          status: PendingActionStatus.waitingForEmail,
        ),
        emailWaitLine: 'Generic e‑mail wait.',
      ),
      'After you confirm your e‑mail, you can send your comment.',
    );
  });
}
