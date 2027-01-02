import 'dart:async';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_sl.dart';
import 'package:art_kubus/models/account_security.dart';
import 'package:art_kubus/providers/account_passkey_provider.dart';
import 'package:art_kubus/providers/account_security_provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/account_passkey_management.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:art_kubus/services/passkey_protection_service.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../auth/browser_session_backend_test.dart'
    show ScriptedSessionApi, sessionJwt;
import '../../support/account_session_fixture.dart';
import '../../support/settings_fixture.dart';
import '../../support/settings_navigation.dart';

Map<String, dynamic> _answer(String lifetime) => <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'capabilities': <String, dynamic>{'sessionControls': true},
        'sessions': <String, dynamic>{
          'lifetime': lifetime,
          'options': <String>['standard', '1d'],
          'pendingLifetime': null,
          'pendingFrom': null,
          'signedOutEverywhereAt': null,
        },
      },
    };

Map<String, dynamic> _pending(String lifetime, Duration from) {
  final answer = _answer(lifetime);
  final sessions = (answer['data'] as Map<String, dynamic>)['sessions']
      as Map<String, dynamic>;
  sessions['pendingLifetime'] = 'standard';
  sessions['pendingFrom'] = DateTime.now().add(from).toUtc().toIso8601String();
  return answer;
}

AccountSecurityProvider _provider({
  required AccountSecurityFetch fetch,
  AccountSecurityLifetimeUpdate? update,
}) =>
    AccountSecurityProvider(
      fetch: fetch,
      updateLifetime: update,
      signOutEverywhere: () async {},
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);

/// The row may stand below the edge of the window.
Future<void> _pressSignOutRow(WidgetTester tester, AppLocalizations l) async {
  final row = find.text(l.securityHubSignOutEverywhereAction);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sign-in choice stays inside the family Settings dialog',
      (tester) async {
    var lifetime = 'standard';
    final provider = _provider(
      fetch: () async => _answer(lifetime),
      update: (next) async {
        lifetime = next;
      },
    );
    addTearDown(provider.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      accountSecurityProvider: provider,
    );
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_choice')), findsOneWidget);
    expect(find.byType(KubusAlertDialog), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text(l.securityHubSignInLength1Day));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_confirmation')), findsOneWidget);
    await tester.tap(find.text(l.commonContinue));
    await tester.pumpAndSettle();

    expect(provider.model?.sessions?.lifetime, AccountSessionLifetime.oneDay);
    expect(find.text(l.securityHubSignInLength1Day), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed length change keeps the old value and explains failure',
      (tester) async {
    final provider = _provider(
      fetch: () async => _answer('standard'),
      update: (_) async => throw const AccountSecurityHttpException(503),
    );
    addTearDown(provider.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      accountSecurityProvider: provider,
    );
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubSignInLength1Day));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.commonContinue));
    await tester.pumpAndSettle();

    expect(provider.model?.sessions?.lifetime, AccountSessionLifetime.standard);
    expect(find.text(l.securityHubSignInLengthStandard), findsOneWidget);
    expect(find.text(l.securityHubAccountSecurityChangeFailed), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing session capability hides the session rows',
      (tester) async {
    final provider = _provider(
      fetch: () async => <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'capabilities': <String, dynamic>{'sessionControls': false},
        },
      },
    );
    addTearDown(provider.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      accountSecurityProvider: provider,
    );
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(find.text(l.securityHubSignInLengthTitle), findsNothing);
    expect(find.text(l.securityHubSignOutEverywhereAction), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed security read offers retry in Settings', (tester) async {
    var failed = true;
    final provider = _provider(
      fetch: () async {
        // Opening the page reads once more; that one fails too.
        if (failed) throw const AccountSecurityHttpException(503);
        return _answer('standard');
      },
    );
    addTearDown(provider.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      accountSecurityProvider: provider,
    );
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    failed = false;
    await tester.tap(find.text(l.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubSignOutEverywhereAction), findsOneWidget);
    expect(find.text(l.commonDidNotLoad), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a retry keeps the row present and inactive until it answers',
      (tester) async {
    final retryAnswer = Completer<Map<String, dynamic>>();
    var failing = true;
    final provider = _provider(
      fetch: () {
        if (failing) {
          return Future<Map<String, dynamic>>.error(
            const AccountSecurityHttpException(503),
          );
        }
        return retryAnswer.future;
      },
    );
    addTearDown(provider.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      accountSecurityProvider: provider,
    );
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    failing = false;
    await tester.tap(find.text(l.commonRetry));
    await tester.pump();

    expect(provider.readFailed, isTrue);
    expect(provider.isLoading, isTrue);
    expect(find.text(l.securityHubSignInLengthTitle), findsOneWidget);
    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pump();
    expect(find.byKey(const Key('settings_choice')), findsNothing);

    retryAnswer.complete(_answer('standard'));
    await tester.pumpAndSettle();
    expect(provider.readFailed, isFalse);
    expect(find.byKey(const Key('settings_choice')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-out confirmation names passkeys kept on other platforms',
      (tester) async {
    final security = _provider(fetch: () async => _answer('standard'));
    final passkeys = AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: false,
        statusOverride: () async => AccountPasskeyStatus(
          passkeys: const [
            AccountPasskey(
              id: 'other-device',
              credentialId: 'credential-other-device',
              deviceLabel: 'Other device',
              purpose: 'account_sign_in',
            ),
          ],
          accountSignInReady: true,
        ),
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(security.dispose);
    addTearDown(passkeys.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      accountSecurityProvider: security,
      accountPasskeyProvider: passkeys,
    );
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(find.text(l.settingsPagePasskeys), findsNothing);
    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();

    expect(
      find.textContaining(l.securityHubSignOutEverywherePasskeysNoteElsewhere),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings search opens sign-out and passkeys in place',
      (tester) async {
    final security = _provider(fetch: () async => _answer('standard'));
    final passkeys = AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: true,
        statusOverride: () async => AccountPasskeyStatus.empty,
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(security.dispose);
    addTearDown(passkeys.dispose);
    await settingsFixture(
      tester,
      const Size(390, 844),
      language: 'sl',
      accountSecurityProvider: security,
      accountPasskeyProvider: passkeys,
    );
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    for (final (query, expected) in [
      ('sign out', l.securityHubSignOutEverywhereAction),
      ('odjava', l.securityHubSignOutEverywhereAction),
      ('passkey', l.settingsPagePasskeys),
      ('ključ', l.settingsPagePasskeys),
    ]) {
      // The hit before this one scrolled the page to its row.
      final search = find.byKey(const Key('settings_search'));
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      // The page behind the open search may show the same row.
      final hit = find.descendant(
        of: find.byType(Dialog),
        matching: find.text(expected),
      );
      expect(hit, findsOneWidget, reason: query);
      await tester.tap(hit);
      await tester.pumpAndSettle();
    }

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(l.securityHubSignOutEverywhereAction), findsOneWidget);
    expect(find.text(l.settingsPagePasskeys), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning to Standard names the wait before it is chosen',
      (tester) async {
    final date = DateTime.now().add(const Duration(days: 1));
    final provider = _provider(
      fetch: () async {
        final answer = _answer('1d');
        final sessions = (answer['data'] as Map<String, dynamic>)['sessions']
            as Map<String, dynamic>;
        sessions['pendingLifetime'] = 'standard';
        sessions['pendingFrom'] = date.toUtc().toIso8601String();
        return answer;
      },
    );
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(
      find.text(l.securityHubSignInLengthPending(
          KubusDateFormat.range(date.toLocal(), null, locale: l.localeName)!)),
      findsOneWidget,
    );
    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pumpAndSettle();
    expect(find.textContaining(l.securityHubSignInLengthStandardChangeHint),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (name, answer, leaves) in [
    ('a failed sign-out keeps this account signed in', 503, false),
    ('an uncertain sign-out signs this device out', 0, true),
    ('a confirmed sign-out says nothing about other devices', 200, true),
  ]) {
    testWidgets(name, (tester) async {
      final provider = AccountSecurityProvider(
        fetch: () async => _answer('standard'),
        signOutEverywhere: () async {
          if (answer == 200) return;
          throw answer == 0
              ? const SocketException('offline')
              : AccountSecurityHttpException(answer);
        },
      )..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);
      addTearDown(provider.dispose);
      await settingsFixture(tester, const Size(390, 844),
          accountSecurityProvider: provider);
      await openSetting(tester, 'settings_row_security');
      final l =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

      await _pressSignOutRow(tester, l);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.securityHubSignOutEverywhereAction).last);
      await tester.pump();

      // The line stands for a few seconds, whenever the sign-out is done.
      var told = false;
      for (var i = 0; i < (leaves ? 140 : 30); i++) {
        told = told ||
            find
                .text(l.securityHubSignedOutHereUnconfirmed)
                .evaluate()
                .isNotEmpty;
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(told, answer == 0);
      expect(BackendApiService().hasAuthSession, !leaves);
      expect(find.text(l.securityHubSignOutEverywhereFailed),
          leaves ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'a tab cleared for another account signs out without the cookie logout',
      (tester) async {
    final api = BackendApiService();
    final session = ScriptedSessionApi();
    var account = 'sample';
    session.restoreScript = () => BrowserSessionResult.success({
          'success': true,
          'data': {
            'token': sessionJwt(account,
                account: account, family: 'family-$account'),
            'user': {'id': account}
          },
        });
    final provider = AccountSecurityProvider(
      api: api,
      fetch: () async => _answer('standard'),
      signOutEverywhere: () async {
        // A second tab has signed in: the cookie is another account's now.
        account = 'other';
        await api.getMyProfile();
        throw TimeoutException('no answer');
      },
    );
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);

    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    api.debugSetBrowserSessionForTesting(
        BrowserSessionController(
            api: session, lock: InProcessBrowserSessionLock()),
        isWeb: () => true);
    addTearDown(() {
      api.debugSetBrowserSessionForTesting(null);
      api.resetCredentialStoreForTesting();
    });
    api.setHttpClient(MockClient((request) async => http.Response(
        '{"success":false}', 401,
        headers: {'content-type': 'application/json'})));
    api.setAuthTokenForTesting(null);
    final restored = api.restoreBrowserSessionForStart();
    await tester.pump(const Duration(seconds: 1));
    expect(await restored, isTrue);
    provider.bindAccount(
        accountId: 'sample',
        isSignedIn: true,
        hasAccountToken: true,
        sessionEpoch: api.authSessionEpoch);
    await tester.pump();
    await tester.pump();
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubSignOutEverywhereAction).last);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(session.restoreCalls, 2, reason: 'the mismatch must have happened');
    expect(api.hasAuthSession, isFalse);
    expect(session.logoutCalls, 0);
  });

  testWidgets('leaving Settings during sign-out still signs this device out',
      (tester) async {
    final answer = Completer<void>();
    final provider = AccountSecurityProvider(
      fetch: () async => _answer('standard'),
      signOutEverywhere: () => answer.future,
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubSignOutEverywhereAction).last);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(BackendApiService().hasAuthSession, isTrue);

    answer.complete();
    await tester.pump(const Duration(seconds: 12));
    expect(BackendApiService().hasAuthSession, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the security page reads the session row each time it opens',
      (tester) async {
    final answers = <Completer<Map<String, dynamic>>>[];
    final provider = _provider(fetch: () {
      answers.add(Completer<Map<String, dynamic>>());
      return answers.last.future;
    });
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    answers.single.complete(_pending('1d', const Duration(days: 1)));
    await tester.pump();
    await openSetting(tester, 'settings_row_security');
    await tester.pump();
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(answers, hasLength(2));
    // The old answer stays while the new one is on its way.
    expect(find.text(l.commonLoading), findsNothing);
    expect(find.text(l.securityHubSignInLength1Day), findsOneWidget);
    expect(find.textContaining('starts on'), findsOneWidget);
    answers.last.complete(_answer('standard'));
    await tester.pump();
    await tester.pump();
    expect(find.text(l.securityHubSignInLengthStandard), findsOneWidget);
    expect(find.textContaining('starts on'), findsNothing);

    await tester.tap(find.byKey(const Key('page_back')));
    await tester.pumpAndSettle();
    await openSetting(tester, 'settings_row_security');
    await tester.pump();
    expect(answers, hasLength(3));
    answers.last.complete(_answer('1d'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a fast device clock does not overrule a pending Standard',
      (tester) async {
    final provider = _provider(
        fetch: () async => _pending('1d', const Duration(minutes: -5)));
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    await tester.pump();
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    expect(find.text(l.securityHubSignInLength1Day), findsOneWidget);
    expect(find.text(l.securityHubSignInLengthStandard), findsNothing);
    expect(find.textContaining('starts on'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reopened page shows the running sign-out and sends no second',
      (tester) async {
    final answer = Completer<void>();
    var calls = 0;
    final provider = AccountSecurityProvider(
      fetch: () async => _answer('standard'),
      signOutEverywhere: () {
        calls++;
        return answer.future;
      },
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubSignOutEverywhereAction).last);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubSigningOut), findsOneWidget);
    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_confirmation')), findsNothing);
    expect(calls, 1);

    answer.completeError(const AccountSecurityHttpException(503));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubSigningOut), findsNothing);
    // The page that did not start it says that it failed.
    expect(find.text(l.securityHubSignOutEverywhereFailed), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubSignOutEverywhereFailed), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a server without passkeys leaves no row to point at',
      (tester) async {
    final passkeys = AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: true,
        statusOverride: () async =>
            throw BackendApiRequestException(statusCode: 404, path: 'x'),
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(passkeys.dispose);
    final provider = _provider(fetch: () async => _answer('standard'));
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider, accountPasskeyProvider: passkeys);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    final row = find.text(l.securityHubSignOutEverywhereAction);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(
        find.textContaining(
            l.securityHubSignOutEverywherePasskeysUnknownNoteElsewhere),
        findsOneWidget);
    expect(l.securityHubSignOutEverywherePasskeysNoteElsewhere,
        contains('a browser that supports passkeys'));
  });

  testWidgets('a retry without an earlier answer says Loading once',
      (tester) async {
    var reads = 0;
    final held = Completer<Map<String, dynamic>>();
    final provider = _provider(fetch: () {
      reads++;
      if (reads < 3) throw const AccountSecurityHttpException(500);
      return held.future;
    });
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    await tester.pump();
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    await tester.tap(find.text(l.commonRetry));
    await tester.pump();
    expect(provider.isLoading, isTrue);
    expect(find.text(l.commonLoading), findsOneWidget);
    held.complete(_answer('standard'));
    await tester.pump();
  });

  testWidgets('a running sign-out says so and cannot be started again',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    final answer = Completer<void>();
    var calls = 0;
    final provider = AccountSecurityProvider(
      fetch: () async => _answer('standard'),
      signOutEverywhere: () {
        calls++;
        return answer.future;
      },
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubSignOutEverywhereAction).last);
    await tester.pumpAndSettle();

    final progress = find.text(l.securityHubSigningOut);
    expect(progress, findsOneWidget);
    expect(tester.getSemantics(progress).flagsCollection.isLiveRegion, isTrue);
    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_confirmation')), findsNothing);
    expect(calls, 1);
    answer.completeError(const AccountSecurityHttpException(503));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubSigningOut), findsNothing);
    semanticsHandle.dispose();
  });

  for (final supported in [false, true]) {
    testWidgets(
        'the sign-out question ${supported ? 'as on the web' : 'says where passkeys are managed'}',
        (tester) async {
      final passkeys = AccountPasskeyProvider(
        management: AccountPasskeyManagement(
          supportedOverride: supported,
          statusOverride: () async => AccountPasskeyStatus(
            passkeys: [
              AccountPasskey(
                  id: 'one', credentialId: 'one', purpose: 'account_sign_in')
            ],
            accountSignInReady: true,
          ),
        ),
      )..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);
      addTearDown(passkeys.dispose);
      final provider = _provider(fetch: () async => _answer('standard'));
      addTearDown(provider.dispose);
      await settingsFixture(tester, const Size(390, 844),
          accountSecurityProvider: provider, accountPasskeyProvider: passkeys);
      await openSetting(tester, 'settings_row_security');
      final l =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;

      final row = find.text(l.securityHubSignOutEverywhereAction);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(
          find.textContaining(supported
              ? l.securityHubSignOutEverywherePasskeysNote
              : l.securityHubSignOutEverywherePasskeysNoteElsewhere),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('the Slovene texts follow their meaning', () {
    final sl = AppLocalizationsSl();
    expect(
        sl.securityHubSignInLengthShortenConfirm,
        'Naprave, ki so se prijavile pred več kot enim dnem, tudi ta, '
        'te bodo prosile za ponovno prijavo.');
    expect(sl.settingsPageIntro, contains('na tej napravi'));
    expect(sl.settingsPageDevice, 'Na tej napravi');
  });

  testWidgets('choosing 1 day again takes a pending Standard back',
      (tester) async {
    final sent = <String>[];
    final provider = _provider(
      fetch: () async {
        final answer = _answer('1d');
        if (sent.isEmpty) {
          final sessions = (answer['data'] as Map<String, dynamic>)['sessions']
              as Map<String, dynamic>;
          sessions['pendingLifetime'] = 'standard';
          sessions['pendingFrom'] = DateTime.now()
              .add(const Duration(days: 1))
              .toUtc()
              .toIso8601String();
        }
        return answer;
      },
      update: (next) async => sent.add(next),
    );
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    Finder choice(String text) => find.descendant(
        of: find.byKey(const Key('settings_choice')),
        matching: find.textContaining(text));

    // Standard is what the person last chose: choosing it changes nothing.
    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pumpAndSettle();
    await tester.tap(choice(l.securityHubSignInLengthStandard).first);
    await tester.pumpAndSettle();
    expect(sent, isEmpty);

    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pumpAndSettle();
    await tester.tap(choice(l.securityHubSignInLength1Day).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_confirmation')), findsNothing);
    expect(sent, ['1d']);
    expect(provider.model?.sessions?.pendingLifetime, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing is offered before the server has answered',
      (tester) async {
    final answer = Completer<Map<String, dynamic>>();
    final provider = _provider(fetch: () => answer.future);
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    expect(find.text(l.securityHubSignInLengthTitle), findsNothing);
    expect(find.text(l.securityHubSignOutEverywhereAction), findsNothing);

    answer.complete(_answer('standard'));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubSignInLengthTitle), findsOneWidget);
    expect(find.text(l.securityHubSignOutEverywhereAction), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed first read shows no length and nothing to change',
      (tester) async {
    final provider = _provider(
        fetch: () async => throw const AccountSecurityHttpException(500));
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    expect(find.text(l.commonRetry), findsOneWidget);
    expect(find.text(l.securityHubSignInLength1Day), findsNothing);
    expect(find.text(l.securityHubSignInLengthStandard), findsNothing);
    expect(find.text(l.securityHubSignOutEverywhereAction), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // R69: the old value is not shown beside the failed read.
  testWidgets('an unread answer cannot be changed', (tester) async {
    var reads = 0;
    final provider = _provider(
      fetch: () async => ++reads == 1
          ? _answer('standard')
          : throw const AccountSecurityHttpException(500),
      update: (_) async {},
    );
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    await provider.setSessionLifetime(AccountSessionLifetime.oneDay);
    await tester.pumpAndSettle();

    expect(find.text(l.securityHubSignInLengthStandard), findsNothing);
    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    await tester.tap(find.text(l.securityHubSignInLengthTitle));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_choice')), findsNothing);
    // Lead ruling on finding 17: no destructive control beside a failed read.
    expect(find.text(l.securityHubSignOutEverywhereAction), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final known in [true, false]) {
    testWidgets(
        'the sign-out question ${known ? 'leaves passkeys out when there are none' : 'says it does not know about passkeys'}',
        (tester) async {
      final security = _provider(fetch: () async => _answer('standard'));
      final passkeys = AccountPasskeyProvider(
        management: AccountPasskeyManagement(
          supportedOverride: true,
          statusOverride: () async => known
              ? AccountPasskeyStatus.empty
              : throw TimeoutException('offline'),
        ),
      )..bindAccount(
          accountId: 'sample', isSignedIn: true, hasAccountToken: true);
      addTearDown(security.dispose);
      addTearDown(passkeys.dispose);
      await settingsFixture(tester, const Size(390, 844),
          accountSecurityProvider: security, accountPasskeyProvider: passkeys);
      await openSetting(tester, 'settings_row_security');
      final l =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
      final row = find.text(l.securityHubSignOutEverywhereAction);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_confirmation')), findsOneWidget);
      expect(find.textContaining(l.securityHubSignOutEverywherePasskeysNote),
          findsNothing);
      expect(
          find.textContaining(
              l.securityHubSignOutEverywherePasskeysUnknownNote),
          known ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a late sign-out answer leaves another account signed in',
      (tester) async {
    final answer = Completer<void>();
    final provider = AccountSecurityProvider(
      fetch: () async => _answer('standard'),
      signOutEverywhere: () => answer.future,
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    await settingsFixture(tester, const Size(390, 844),
        accountSecurityProvider: provider);
    await openSetting(tester, 'settings_row_security');
    final l = AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    await _pressSignOutRow(tester, l);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubSignOutEverywhereAction).last);
    await tester.pump();

    AccountSessionFixture.start(accountId: 'other', email: 'b@example.test');
    provider.bindAccount(
        accountId: 'other', isSignedIn: true, hasAccountToken: true);
    answer.complete();
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();

    expect(BackendApiService().hasAuthSession, isTrue);
    expect(BackendApiService().authAccountKey, 'other');
    expect(find.text(l.securityHubSignOutEverywhereFailed), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
