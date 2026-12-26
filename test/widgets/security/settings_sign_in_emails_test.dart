import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_security_answers.dart';
import '../../support/settings_fixture.dart';
import '../../support/settings_navigation.dart';

Future<AppLocalizations> _open(
  WidgetTester tester,
  AccountSecurityProvider provider,
) async {
  addTearDown(provider.dispose);
  await settingsFixture(tester, const Size(390, 844),
      accountSecurityProvider: provider);
  await openSetting(tester, 'settings_row_security');
  return AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
}

AccountSecurityProvider _provider({
  required AccountSecurityFetch fetch,
  AccountSecurityNoticesUpdate? update,
}) =>
    AccountSecurityProvider(
        fetch: fetch, updateSignInNotices: update ?? (_) async => null)
      ..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);

SettingsCheck _check(WidgetTester tester, String title) =>
    tester.widget<SettingsCheck>(settingsCheck(title));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('stands after Sign out everywhere and writes the choice',
      (tester) async {
    var enabled = true;
    final stops = DateTime.utc(2026, 12, 24);
    final l = await _open(
      tester,
      _provider(
        fetch: () async => accountSecurityAnswer(
          sessions: sessionsBlock(),
          signInNotices: noticesBlock(
              enabled: enabled,
              stopsAt: enabled ? null : stops.toIso8601String()),
        ),
        update: (value) async => enabled = value,
      ),
    );
    final row = settingsCheck(l.securityHubSignInEmailsTitle);
    expect(_check(tester, l.securityHubSignInEmailsTitle).value, isTrue);
    expect(
        tester.getTopLeft(row).dy,
        greaterThan(tester
            .getTopLeft(find.text(l.securityHubSignOutEverywhereAction))
            .dy));
    expect(tester.getSize(row).height, greaterThanOrEqualTo(48));

    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_confirmation')), findsNothing);
    expect(_check(tester, l.securityHubSignInEmailsTitle).value, isFalse);
    expect(
        find.textContaining(l.securityHubSignInEmailsStopsAt(
            KubusDateFormat.range(stops.toLocal(), null,
                locale: l.localeName)!)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('is off and disabled without an email', (tester) async {
    final l = await _open(
      tester,
      _provider(
        fetch: () async => accountSecurityAnswer(
            signInNotices: noticesBlock(available: false)),
      ),
    );

    final check = _check(tester, l.securityHubSignInEmailsTitle);
    expect(check.value, isFalse);
    expect(check.onChanged, isNull);
    expect(find.textContaining(l.securityHubSignInEmailsUnavailable),
        findsOneWidget);
    expect(find.text(l.securityHubSignInLengthTitle), findsNothing);
  });

  testWidgets('says when a change failed and keeps the old value',
      (tester) async {
    final l = await _open(
      tester,
      _provider(
        fetch: () async => accountSecurityAnswer(signInNotices: noticesBlock()),
        update: (_) async => throw const AccountSecurityHttpException(503),
      ),
    );
    final row = settingsCheck(l.securityHubSignInEmailsTitle);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(_check(tester, l.securityHubSignInEmailsTitle).value, isTrue);
    expect(find.text(l.securityHubAccountSecurityChangeFailed), findsOneWidget);
  });

  // R69: a read-back that failed shows its own line and no switch.
  testWidgets('an unread answer after a change has its own load line',
      (tester) async {
    var reads = 0;
    final l = await _open(
      tester,
      _provider(
        fetch: () async => ++reads < 3
            ? accountSecurityAnswer(
                sessions: sessionsBlock(), signInNotices: noticesBlock())
            : throw const AccountSecurityHttpException(503),
        update: (_) async => {
          'success': true,
          'data': {'signInNotices': noticesBlock(enabled: false)},
        },
      ),
    );
    final row = settingsCheck(l.securityHubSignInEmailsTitle);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(row, findsNothing);
    final line = find.text(l.commonDidNotLoad);
    expect(line, findsOneWidget);
    expect(
        tester.getTopLeft(line).dy,
        greaterThan(
            tester.getTopLeft(find.text(l.securityHubSignInEmailsTitle)).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the row and its Retry stay after two failed reads',
      (tester) async {
    var down = false;
    final provider = _provider(
      fetch: () async => down
          ? throw const AccountSecurityHttpException(503)
          : accountSecurityAnswer(signInNotices: noticesBlock()),
    );
    final l = await _open(tester, provider);

    down = true;
    await provider.reread();
    await tester.pumpAndSettle();
    for (var tries = 0; tries < 2; tries++) {
      final retry = find.text(l.commonRetry);
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text(l.securityHubSignInEmailsTitle), findsOneWidget);
      expect(settingsCheck(l.securityHubSignInEmailsTitle), findsNothing);
      expect(find.text(l.commonDidNotLoad), findsOneWidget);
    }

    down = false;
    await tester.ensureVisible(find.text(l.commonRetry));
    await tester.tap(find.text(l.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l.commonDidNotLoad), findsNothing);
  });

  testWidgets('the session row and the rest stay after two failed reads',
      (tester) async {
    var down = false;
    final provider = _provider(
      fetch: () async => down
          ? throw const AccountSecurityHttpException(503)
          : accountSecurityAnswer(
              sessions: sessionsBlock(), signInNotices: noticesBlock()),
    );
    final l = await _open(tester, provider);

    down = true;
    await provider.reread();
    await tester.pumpAndSettle();
    for (var tries = 0; tries < 2; tries++) {
      // The session row's own Retry is the first on the page.
      final retry = find.text(l.commonRetry).first;
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text(l.securityHubSignInLengthTitle), findsOneWidget);
      expect(find.text(l.securityHubSignInEmailsTitle), findsOneWidget);
      expect(settingsCheck(l.securityHubSignInEmailsTitle), findsNothing);
    }
  });

  testWidgets('is absent without the capability', (tester) async {
    final l = await _open(
      tester,
      _provider(
          fetch: () async => accountSecurityAnswer(sessions: sessionsBlock())),
    );

    expect(settingsCheck(l.securityHubSignInEmailsTitle), findsNothing);
    expect(find.text(l.securityHubSignInLengthTitle), findsOneWidget);
  });
}
