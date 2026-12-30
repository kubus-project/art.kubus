import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/screens/security/two_step_manage_screen.dart';
import 'package:art_kubus/screens/security/two_step_setup_screen.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import '../../support/account_security_answers.dart';
import '../../support/settings_fixture.dart';
import '../../support/settings_navigation.dart';
import '../../support/two_factor_answers.dart';

Future<AppLocalizations> _open(
  WidgetTester tester,
  Map<String, dynamic>? twoFactor, {
  String language = 'en',
  bool? twoFactorCapability,
}) async =>
    _openAnswer(
      tester,
      accountSecurityAnswer(
        sessions: sessionsBlock(),
        twoFactor: twoFactor,
        twoFactorCapability: twoFactorCapability,
      ),
      language: language,
    );

Future<AppLocalizations> _openAnswer(
  WidgetTester tester,
  Map<String, dynamic> answer, {
  String language = 'en',
}) async {
  final provider = AccountSecurityProvider(fetch: () async => answer)
    ..bindAccount(accountId: 'sample', isSignedIn: true, hasAccountToken: true);
  addTearDown(provider.dispose);
  await settingsFixture(tester, const Size(390, 844),
      language: language, accountSecurityProvider: provider);
  await openSetting(tester, 'settings_row_security');
  return AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
}

Future<void> _press(WidgetTester tester, String key) async {
  final button = find.byKey(Key(key));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final rowKey = find.byKey(const ValueKey('settings_row_twoStep'));

  testWidgets('off: it stands first and the row itself sets up',
      (tester) async {
    final l = await _open(tester, twoFactorBlock());

    final row = find.text(l.securityHubTwoStepTitle);
    expect(row, findsOneWidget);
    expect(find.descendant(of: rowKey, matching: find.text(l.commonOff)),
        findsOneWidget);
    expect(find.text(l.securityHubTwoStepSetUpAction), findsNothing);
    expect(tester.getTopLeft(row).dy,
        lessThan(tester.getTopLeft(find.text(l.authSecureAccountTitle)).dy));
    final icons = tester.widgetList<KubusIcon>(
        find.descendant(of: rowKey, matching: find.byType(KubusIcon)));
    expect(icons.first.glyph, KubusGlyph.phone);

    await tester.ensureVisible(rowKey);
    await tester.tap(rowKey);
    await tester.pumpAndSettle();
    expect(find.byType(TwoStepSetupScreen), findsOneWidget);
  });

  testWidgets('on: new codes and turning off are rows of their own',
      (tester) async {
    final l = await _open(tester, twoFactorBlock(enabled: true, remaining: 7));

    expect(find.descendant(of: rowKey, matching: find.text(l.commonOn)),
        findsOneWidget);
    expect(find.textContaining('7'), findsWidgets);
    final codes = find.text(l.securityHubTwoStepRecoveryCodesAction);
    final off = find.text(l.securityHubTwoStepTurnOffAction);
    final edge = tester.getTopLeft(find.text(l.securityHubTwoStepTitle)).dx;
    expect(tester.getTopLeft(codes).dx, edge);
    expect(tester.getTopLeft(off).dx, edge);
    for (final key in ['two_step_new_codes', 'two_step_turn_off']) {
      expect(
          tester
              .widgetList<KubusIcon>(find.descendant(
                  of: find.byKey(Key(key)), matching: find.byType(KubusIcon)))
              .single
              .glyph,
          KubusGlyph.chevron);
    }
    await _press(tester, 'two_step_turn_off');
    expect(
        tester
            .widget<TwoStepManageScreen>(find.byType(TwoStepManageScreen))
            .task,
        TwoStepTask.turnOff);
  });

  testWidgets('without a password it says why and offers to add one',
      (tester) async {
    final l = await _open(tester,
        twoFactorBlock(eligible: false, ineligibleReason: 'no_password'));

    expect(
        find.textContaining(l.securityHubTwoStepNeedsPassword), findsOneWidget);
    expect(find.text(l.twoStepAddPasswordAction), findsOneWidget);
    expect(find.byKey(const Key('two_step_set_up')), findsNothing);
  });

  testWidgets('a waiting reset is shown with a way to cancel it',
      (tester) async {
    final l = await _open(
      tester,
      twoFactorBlock(enabled: true, authenticatorAvailable: false, recovery: {
        'requestedAt': '2027-01-01T10:00:00Z',
        'availableAt': '2027-01-04T10:00:00Z',
        'expiresAt': '2027-01-05T10:00:00Z',
      }),
      twoFactorCapability: false,
    );

    final cancel = find.byKey(const Key('two_step_cancel_reset'));
    expect(find.text(l.twoStepRecoveryCancelAction), findsOneWidget);
    expect(find.text(l.securityHubTwoStepRecoveryCodesAction), findsNothing);
    final sentence =
        find.textContaining(l.twoStepRecoveryBanner('').split(' ').first);
    expect(
        tester.getTopLeft(cancel).dy - tester.getBottomLeft(sentence.last).dy,
        13);

    final sent = <String>[];
    BackendApiService().setHttpClient(MockClient((request) async {
      sent.add('${request.method} ${request.url.path}');
      return jsonAnswer(200, {'success': true, 'data': <String, dynamic>{}});
    }));
    await _press(tester, 'two_step_cancel_reset');

    expect(sent.where((line) => line.contains('/two-factor/recovery/cancel')),
        ['POST /api/auth/two-factor/recovery/cancel']);
  });

  testWidgets('a server without two-step shows no row', (tester) async {
    final l = await _open(tester, null);

    expect(find.text(l.securityHubTwoStepTitle), findsNothing);
    expect(find.text(l.authSecureAccountTitle), findsOneWidget);
  });

  testWidgets('without working codes nothing that needs one is offered',
      (tester) async {
    final l =
        await _open(tester, twoFactorBlock(authenticatorAvailable: false));

    expect(find.textContaining(l.twoStepUnavailable), findsOneWidget);
    await tester.ensureVisible(rowKey);
    await tester.tap(rowKey);
    await tester.pumpAndSettle();
    expect(find.byType(TwoStepSetupScreen), findsNothing);
  });

  testWidgets('without working codes it can still be turned off',
      (tester) async {
    final l = await _open(
        tester, twoFactorBlock(enabled: true, authenticatorAvailable: false));

    expect(find.text(l.securityHubTwoStepRecoveryCodesAction), findsNothing);
    await _press(tester, 'two_step_turn_off');
    expect(find.text(l.twoStepRecoveryCodeLabel), findsWidgets);
    expect(find.text(l.twoStepChallengeUseApp), findsNothing);
  });

  testWidgets('keeps the exact enabled answer when capability is false',
      (tester) async {
    final l = await _openAnswer(
      tester,
      accountSecurityAnswer(
        twoFactorCapability: false,
        twoFactor: const <String, dynamic>{
          'enabled': true,
          'authenticatorAvailable': false,
        },
      ),
    );

    expect(find.text(l.securityHubTwoStepTitle), findsOneWidget);
    expect(find.text(l.securityHubTwoStepTurnOffAction), findsOneWidget);
    expect(find.text(l.securityHubTwoStepRecoveryCodesAction), findsNothing);
    expect(find.text(l.securityHubTwoStepSetUpAction), findsNothing);

    await _press(tester, 'two_step_turn_off');
    expect(find.byType(TwoStepManageScreen), findsOneWidget);
    expect(find.text(l.twoStepRecoveryCodeLabel), findsWidgets);
    expect(find.text(l.twoStepChallengeUseApp), findsNothing);
  });

  testWidgets('a disabled block with false capability stays hidden',
      (tester) async {
    final l = await _open(tester, twoFactorBlock(), twoFactorCapability: false);

    expect(find.text(l.securityHubTwoStepTitle), findsNothing);
  });

  for (final language in const ['en', 'sl']) {
    testWidgets(
        'enabled cooldown row and page use local date and time ($language)',
        (tester) async {
      final eligibleAt = DateTime.utc(2027, 1, 3, 10, 25);
      final l = await _open(
        tester,
        twoFactorBlock(
          enabled: true,
          eligible: false,
          ineligibleReason: 'password_too_new',
          eligibleAt: eligibleAt.toIso8601String(),
          resetDelayHours: 72,
        ),
        language: language,
      );
      final cooldown = l.securityHubTwoStepPasswordCooldown(
          KubusDateFormat.dateTime(
              tester.element(find.byType(Scaffold).last), eligibleAt));

      // The row's help is one text of several sentences.
      expect(find.textContaining(cooldown), findsOneWidget);
      expect(find.textContaining(l.securityHubTwoStepRecoveryResetDelay(72)),
          findsOneWidget);

      await _press(tester, 'two_step_turn_off');
      expect(find.text(cooldown), findsOneWidget);
    });

    testWidgets(
        'password-too-new refusal shows the same sentence and unlocks ($language)',
        (tester) async {
      final eligibleAt = DateTime.now().add(const Duration(seconds: 3));
      final l = await _open(
        tester,
        twoFactorBlock(enabled: true, authenticatorAvailable: false),
        language: language,
      );
      await _press(tester, 'two_step_turn_off');
      BackendApiService()
          .setHttpClient(MockClient((_) async => passwordTooNew(eligibleAt)));

      await tester.enterText(
          find.byKey(const ValueKey('two_step_password')), 'made-up-password');
      await tester.enterText(
          find.byKey(const ValueKey('two_step_recovery_field')), 'ABCD123456');
      await tester.pump();
      final submit = find.byType(KubusButton);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      final cooldown = l.securityHubTwoStepPasswordCooldown(
          KubusDateFormat.dateTime(
              tester.element(find.byType(Scaffold).last), eligibleAt));
      expect(find.text(cooldown), findsOneWidget);
      expect(find.text(l.twoStepUnavailable), findsNothing);
      expect(tester.widget<KubusButton>(submit).onPressed, isNull);

      await tester.pump(const Duration(seconds: 4));
      expect(tester.widget<KubusButton>(submit).onPressed, isNotNull);
    });
  }

  testWidgets('a new-code refusal keeps the server cooldown time',
      (tester) async {
    final eligibleAt = DateTime.now().add(const Duration(seconds: 3));
    final l = await _open(
        tester, twoFactorBlock(enabled: true, authenticatorAvailable: true));
    await _press(tester, 'two_step_new_codes');
    BackendApiService()
        .setHttpClient(MockClient((_) async => passwordTooNew(eligibleAt)));

    await tester.enterText(
        find.byKey(const ValueKey('two_step_code_field')), '123456');
    await tester.pump();
    final submit = find.byType(KubusButton);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    final cooldown = l.securityHubTwoStepPasswordCooldown(
        KubusDateFormat.dateTime(
            tester.element(find.byType(Scaffold).last), eligibleAt));
    expect(find.text(cooldown), findsOneWidget);
    expect(find.text(l.twoStepUnavailable), findsNothing);
  });

  // Finding 19: what the server did not say is left out, never 0.
  for (final (language, date, count) in <(String, bool, int?)>[
    ('en', true, null),
    ('en', false, 7),
    ('sl', false, null),
    ('en', true, 0),
    ('en', false, 0),
  ]) {
    testWidgets('on, date: $date, codes: $count ($language)', (tester) async {
      final block = twoFactorBlock(enabled: true);
      if (!date) block['confirmedAt'] = null;
      block['recoveryCodesRemaining'] = count;
      final l = await _open(tester, block, language: language);
      final day = KubusDateFormat.range(
          DateTime.utc(2026, 12, 1, 10).toLocal(), null,
          locale: l.localeName)!;

      expect(find.textContaining(l.securityHubTwoStepDescriptionOff),
          findsNothing);
      final expected = date && count != null
          ? l.securityHubTwoStepDescriptionOn(count, day)
          : [
              date ? l.securityHubTwoStepOnSince(day) : l.securityHubTwoStepOn,
              if (count != null) l.securityHubTwoStepCodesLeft(count),
            ].join(' ');
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Text && widget.data?.split('\n').first == expected),
          findsOneWidget);
    });
  }

  // Finding 18: a failed read shows no old value beside it.
  for (final language in ['en', 'sl']) {
    testWidgets('a failed second read shows no old state ($language)',
        (tester) async {
      var down = false;
      final provider = AccountSecurityProvider(fetch: () async {
        if (down) throw const AccountSecurityHttpException(503);
        return accountSecurityAnswer(
            sessions: sessionsBlock(),
            signInNotices: noticesBlock(),
            twoFactor: twoFactorBlock(enabled: true, remaining: 7));
      })
        ..bindAccount(
            accountId: 'sample', isSignedIn: true, hasAccountToken: true);
      addTearDown(provider.dispose);
      await settingsFixture(tester, const Size(390, 844),
          language: language, accountSecurityProvider: provider);
      await openSetting(tester, 'settings_row_security');
      final l =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

      down = true;
      await provider.reread();
      await tester.pumpAndSettle();

      expect(find.text(l.securityHubTwoStepTitle), findsOneWidget);
      expect(find.text(l.commonOn), findsNothing);
      expect(find.textContaining('7'), findsNothing);
      expect(find.byKey(const Key('two_step_turn_off')), findsNothing);
      expect(find.byKey(const Key('two_step_new_codes')), findsNothing);
      expect(find.text(l.securityHubSignInLengthStandard), findsNothing);
      expect(settingsCheck(l.securityHubSignInEmailsTitle), findsNothing);
      expect(find.text(l.commonDidNotLoad), findsOneWidget);
      expect(find.text(l.commonRetry), findsOneWidget);

      down = false;
      await tester.ensureVisible(find.text(l.commonRetry));
      await tester.tap(find.text(l.commonRetry));
      await tester.pumpAndSettle();
      expect(find.text(l.commonDidNotLoad), findsNothing);
      expect(find.text(l.commonOn), findsOneWidget);
      expect(settingsCheck(l.securityHubSignInEmailsTitle), findsOneWidget);
    });
  }
}
