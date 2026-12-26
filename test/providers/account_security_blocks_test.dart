import 'dart:async';

import 'package:art_kubus/models/account_security.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/account_security_answers.dart';

Future<AccountSecurityProvider> _bound(AccountSecurityProvider provider) async {
  provider.bindAccount(
      accountId: 'account-a', isSignedIn: true, hasAccountToken: true);
  addTearDown(provider.dispose);
  await Future<void>.delayed(Duration.zero);
  return provider;
}

void main() {
  group('independent blocks', () {
    test('a broken sessions block leaves the other rows', () {
      final answer = accountSecurityAnswer(
        sessions: <String, dynamic>{'lifetime': 'standard'},
        signInNotices: noticesBlock(),
        activityRetention: retentionBlock(days: 90),
      );
      final model = AccountSecurityModel.tryParse(answer)!;

      expect(model.hasSessionControls, isFalse);
      expect(model.signInNotices?.enabled, isTrue);
      expect(model.activityRetention?.days, 90);
    });

    for (final (name, broken) in [
      ('no enabled', <String, dynamic>{'available': true, 'stopsAt': null}),
      ('no stopsAt', <String, dynamic>{'enabled': true, 'available': true}),
      (
        'a date that is none',
        <String, dynamic>{'enabled': false, 'available': true, 'stopsAt': 'x'}
      ),
    ]) {
      test('a notices block with $name hides only its own row', () {
        final model = AccountSecurityModel.tryParse(accountSecurityAnswer(
            sessions: sessionsBlock(), signInNotices: broken))!;

        expect(model.signInNotices, isNull);
        expect(model.hasSessionControls, isTrue);
      });
    }

    for (final (name, broken) in [
      ('no days', retentionBlock()..remove('days')),
      ('days that are no option', retentionBlock(days: 30)),
      ('no effectiveFrom', retentionBlock()..remove('effectiveFrom')),
      ('a date that is none', retentionBlock(effectiveFrom: 'x')),
    ]) {
      test('a retention block with $name hides only its own row', () {
        final model = AccountSecurityModel.tryParse(accountSecurityAnswer(
            sessions: sessionsBlock(), activityRetention: broken))!;

        expect(model.activityRetention, isNull);
        expect(model.hasSessionControls, isTrue);
      });
    }

    test('nothing usable in an answer is a failed read', () {
      expect(
        AccountSecurityModel.tryParse(accountSecurityAnswer(
            signInNotices: <String, dynamic>{'enabled': true})),
        isNull,
      );
    });
  });

  group('two-step blocks', () {
    // The old parser drops this enabled block because capability is false and
    // eligibility is absent from the server's minimal outage answer.
    test('keeps the exact enabled answer when its capability is false',
        () async {
      final answer = accountSecurityAnswer(
        twoFactorCapability: false,
        twoFactor: const <String, dynamic>{
          'enabled': true,
          'authenticatorAvailable': false,
        },
      );

      final model = AccountSecurityModel.tryParse(answer);
      expect(model?.twoFactor?.enabled, isTrue);
      expect(model?.twoFactor?.eligible, isNull);
      expect(model?.twoFactor?.authenticatorAvailable, isFalse);

      final provider = await _bound(AccountSecurityProvider(
        fetch: () async => answer,
      ));
      expect(provider.model?.twoFactor?.enabled, isTrue);
      expect(provider.model?.twoFactor?.authenticatorAvailable, isFalse);
    });

    test('a false capability does not expose a disabled block', () {
      final answer = accountSecurityAnswer(
        twoFactorCapability: false,
        twoFactor: twoFactorBlock(),
      );

      expect(AccountSecurityModel.tryParse(answer)?.twoFactor, isNull);
    });

    test('keeps the server email-reset delay', () {
      final model = AccountSecurityModel.tryParse(accountSecurityAnswer(
          twoFactor: twoFactorBlock(enabled: true, resetDelayHours: 72)))!;

      expect(model.twoFactor?.resetDelayHours, 72);
    });
  });

  group('new sign-in emails', () {
    test('sends the choice and shows what the server then says', () async {
      var enabled = true;
      final sent = <bool>[];
      final provider = await _bound(AccountSecurityProvider(
        fetch: () async => accountSecurityAnswer(
            signInNotices: noticesBlock(
                enabled: enabled,
                stopsAt: enabled ? null : '2026-12-24T00:00:00.000Z')),
        updateSignInNotices: (value) async {
          sent.add(value);
          enabled = value;
          return null;
        },
      ));

      expect(await provider.setSignInNotices(false), isTrue);

      expect(sent, [false]);
      expect(provider.model?.signInNotices?.enabled, isFalse);
      expect(provider.model?.signInNotices?.stopsAt, isNotNull);
    });

    test('a failed change keeps the old value and says so', () async {
      final provider = await _bound(AccountSecurityProvider(
        fetch: () async => accountSecurityAnswer(signInNotices: noticesBlock()),
        updateSignInNotices: (_) async =>
            throw const AccountSecurityHttpException(503),
      ));

      expect(await provider.setSignInNotices(false), isFalse);

      expect(provider.model?.signInNotices?.enabled, isTrue);
      expect(provider.noticesChangeFailed, isTrue);
    });
  });

  group('activity history', () {
    Map<String, dynamic> answer(int? days, [String? from]) =>
        accountSecurityAnswer(
            activityRetention: retentionBlock(days: days, effectiveFrom: from));

    test('sends the days, and null for keeping everything', () async {
      int? days = 365;
      final sent = <int?>[];
      final provider = await _bound(AccountSecurityProvider(
        fetch: () async => answer(days),
        updateActivityRetention: (value) async {
          sent.add(value);
          days = value;
          return null;
        },
      ));

      expect(await provider.setActivityRetention(null), isTrue);

      expect(sent, [null]);
      expect(provider.model?.activityRetention?.days, isNull);
    });

    test('a 429 keeps the old value and is told apart', () async {
      final provider = await _bound(AccountSecurityProvider(
        fetch: () async => answer(365),
        updateActivityRetention: (_) async =>
            throw const AccountSecurityHttpException(429),
      ));

      expect(await provider.setActivityRetention(90), isFalse);

      expect(provider.model?.activityRetention?.days, 365);
      expect(provider.retentionChangeFailed, isTrue);
      expect(provider.retentionLimited, isTrue);
    });

    test('only a choice in force is used on this device', () async {
      var reply = answer(90, '2026-12-23T10:00:00.000Z');
      var fail = false;
      final provider = await _bound(AccountSecurityProvider(
        fetch: () async =>
            fail ? throw const AccountSecurityHttpException(503) : reply,
      ));
      expect(provider.retentionCutoffInForce, isNull);

      reply = answer(null);
      await provider.refresh();
      expect(provider.retentionCutoffInForce, isNull);

      reply = accountSecurityAnswer(
          activityRetention:
              retentionBlock(days: 90, asOf: '2026-12-22T09:00:00.000Z'));
      await provider.refresh();
      expect(provider.retentionCutoffInForce, DateTime.utc(2026, 9, 23, 9));

      fail = true;
      await provider.reread();
      expect(provider.retentionCutoffInForce, isNull);
    });

    for (final (name, block) in [
      ('no asOf', retentionBlock(days: 90)..remove('asOf')),
      ('an asOf that is no time', retentionBlock(days: 90, asOf: 'x')),
    ]) {
      test('gives no cutoff with $name, and keeps the row', () async {
        final provider = await _bound(AccountSecurityProvider(
            fetch: () async =>
                accountSecurityAnswer(activityRetention: block)));

        expect(provider.model?.activityRetention?.days, 90);
        expect(provider.retentionCutoffInForce, isNull);
      });
    }
  });

  group('an accepted change', () {
    test('is shown from the PUT answer when the reread fails', () async {
      var reads = 0;
      final provider = await _bound(AccountSecurityProvider(
        fetch: () async => ++reads == 1
            ? accountSecurityAnswer(
                signInNotices: noticesBlock(),
                activityRetention: retentionBlock(days: 365))
            : throw const AccountSecurityHttpException(503),
        updateSignInNotices: (_) async => {
          'success': true,
          'data': {'signInNotices': noticesBlock(enabled: false)},
        },
        updateActivityRetention: (_) async => {
          'success': true,
          'data': {'activityRetention': retentionBlock(days: 730)},
        },
      ));

      expect(await provider.setSignInNotices(false), isTrue);
      expect(provider.model?.signInNotices?.enabled, isFalse);
      expect(provider.noticesReadFailed, isTrue);
      expect(provider.readFailed, isFalse);
      expect(provider.retentionReadFailed, isFalse);

      expect(await provider.setActivityRetention(730), isTrue);
      expect(provider.model?.activityRetention?.days, 730);
      expect(provider.retentionReadFailed, isTrue);
    });

    test('is not undone by a read that started before it', () async {
      final slow = Completer<Map<String, dynamic>>();
      var reads = 0;
      final provider = await _bound(AccountSecurityProvider(
        fetch: () {
          reads++;
          if (reads == 2) return slow.future;
          return Future.value(accountSecurityAnswer(
              signInNotices: noticesBlock(enabled: reads == 1)));
        },
        updateSignInNotices: (_) async => null,
      ));
      final earlier = provider.reread();

      await provider.setSignInNotices(false);
      slow.complete(accountSecurityAnswer(signInNotices: noticesBlock()));
      await earlier;

      expect(provider.model?.signInNotices?.enabled, isFalse);
    });
  });

  group('a failure line', () {
    test('is not cleared by a read that started before the failure', () async {
      final own = Completer<Map<String, dynamic>>();
      final other = Completer<Map<String, dynamic>>();
      var reads = 0;
      Map<String, dynamic> answer() =>
          accountSecurityAnswer(signInNotices: noticesBlock());
      final provider = await _bound(AccountSecurityProvider(
        fetch: () => switch (++reads) {
          2 => own.future,
          3 => other.future,
          _ => Future.value(answer()),
        },
        updateSignInNotices: (_) async =>
            throw const AccountSecurityHttpException(503),
      ));
      final change = provider.setSignInNotices(false);
      await Future<void>.delayed(Duration.zero);
      // Starts while the change is still reading, so before its failure.
      final earlier = provider.reread();
      own.complete(answer());
      await change;
      expect(provider.noticesChangeFailed, isTrue);

      other.complete(answer());
      await earlier;
      expect(provider.noticesChangeFailed, isTrue);

      await provider.reread();
      expect(provider.noticesChangeFailed, isFalse);
    });
  });
}
