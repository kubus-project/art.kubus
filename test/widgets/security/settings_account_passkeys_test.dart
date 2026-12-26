import '../../support/two_factor_answers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/testing.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:art_kubus/screens/web3/wallet/wallet_backup_protection_screen.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/account_passkey_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/account_passkey_management.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/passkey_error_mapper.dart';
import 'package:art_kubus/services/passkey_protection_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_session_fixture.dart';
import '../../support/settings_fixture.dart';
import '../../support/settings_navigation.dart';

class _Ceremony extends PasskeyProtectionService {
  final answer = Completer<Map<String, dynamic>>();
  int prompts = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<bool> supported() async => true;

  @override
  Future<Map<String, dynamic>> create(Map<String, dynamic> options) {
    prompts++;
    return answer.future;
  }
}

class _Gate extends SecurityGateProvider {
  _Gate(this.allowed);
  final bool allowed;

  @override
  Future<bool> requireSensitiveActionVerification() async => allowed;
}

AccountPasskey _passkey(String id, String label, String purpose) =>
    AccountPasskey(
      id: id,
      credentialId: 'credential-$id',
      deviceLabel: label,
      purpose: purpose,
      createdAt: DateTime.utc(2026, 12, 10),
    );

AccountPasskeyProvider _provider(
  List<AccountPasskey> entries, {
  bool supported = true,
  Future<void> Function(String)? add,
  Future<void> Function(String)? remove,
}) =>
    AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: supported,
        statusOverride: () async => AccountPasskeyStatus(
          passkeys: List<AccountPasskey>.of(entries),
          accountSignInReady: entries.isNotEmpty,
        ),
        addOverride: add,
        removeOverride: remove,
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);

AccountPasskeyProvider _failing(AccountPasskeyStatus Function() read) =>
    AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: true,
        statusOverride: () async => read(),
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);

Future<AppLocalizations> _open(
  WidgetTester tester,
  AccountPasskeyProvider provider, {
  SecurityGateProvider? gate,
  String language = 'en',
}) async {
  await settingsFixture(
    tester,
    const Size(390, 844),
    language: language,
    accountPasskeyProvider: provider,
    securityGateProvider: gate,
  );
  await openSetting(tester, 'settings_row_security');
  return AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('unsupported platform hides the account passkey row',
      (tester) async {
    final provider = _provider(
      [_passkey('existing', 'Another device', 'account_sign_in')],
      supported: false,
    );
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);

    expect(find.text(l.settingsPagePasskeys), findsNothing);
    expect(provider.passkeyCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty passkey list shows zero and add in the open row',
      (tester) async {
    final provider = _provider(const []);
    addTearDown(provider.dispose);
    final gate = _Gate(true);
    addTearDown(gate.dispose);
    final l = await _open(tester, provider, gate: gate);

    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubRegisteredCount(0)), findsOneWidget);
    expect(find.text(l.accountPasskeyNotConfiguredStatus), findsOneWidget);
    expect(find.text(l.securityHubAddAccountPasskey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('passkey list shows account credentials with local dates',
      (tester) async {
    final entries = <AccountPasskey>[
      _passkey('account', 'This phone', 'account_sign_in'),
      _passkey('both', 'Recovery key', 'both'),
      _passkey('recovery', 'Wallet key', 'wallet_recovery'),
    ];
    final provider = _provider(entries);
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();

    final date = KubusDateFormat.range(
      DateTime.utc(2026, 12, 10).toLocal(),
      null,
      locale: l.localeName,
    )!;
    expect(find.text(l.securityHubRegisteredCount(2)), findsOneWidget);
    expect(find.text('This phone'), findsOneWidget);
    expect(find.text(date), findsNWidgets(2));
    expect(find.text('Recovery key'), findsOneWidget);
    expect(find.text('Wallet key'), findsNothing);
    expect(find.textContaining('wallet'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remove asks first and then calls the account passkey service',
      (tester) async {
    final entries = <AccountPasskey>[
      _passkey('one', 'This phone', 'account_sign_in')
    ];
    var removes = 0;
    final provider = _provider(entries, remove: (id) async {
      removes++;
      entries.removeWhere((key) => key.id == id);
    });
    addTearDown(provider.dispose);
    final gate = _Gate(true);
    addTearDown(gate.dispose);
    final l = await _open(tester, provider, gate: gate);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l.accountPasskeyRemoveAction));
    await tester.pumpAndSettle();
    expect(removes, 0);
    expect(find.byKey(const Key('settings_confirmation')), findsOneWidget);
    await tester.tap(find.text(l.accountPasskeyRemoveAction).last);
    await tester.pumpAndSettle();

    expect(removes, 1);
    expect(provider.passkeyCount, 0);
    expect(find.text(l.accountPasskeyNotConfiguredStatus), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed local verification leaves passkeys unchanged',
      (tester) async {
    var adds = 0;
    final provider = _provider(const [], add: (_) async {
      adds++;
    });
    addTearDown(provider.dispose);
    final gate = _Gate(false);
    addTearDown(gate.dispose);
    final l = await _open(tester, provider, gate: gate);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubAddAccountPasskey));
    await tester.pumpAndSettle();

    expect(adds, 0);
    expect(provider.passkeyCount, 0);
    expect(find.text(l.securityHubAuthenticationFailed), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed passkey service call uses the family error snackbar',
      (tester) async {
    final provider = _provider(
      const [],
      add: (_) async => throw BackendApiRequestException(
        statusCode: 500,
        path: '/passkey',
        body: '{"message":"SERVER RAW PASSKEY TEXT"}',
      ),
    );
    addTearDown(provider.dispose);
    final gate = _Gate(true);
    addTearDown(gate.dispose);
    final l = await _open(tester, provider, gate: gate);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubAddAccountPasskey));
    await tester.pumpAndSettle();

    // A person never reads the text of an exception.
    expect(find.text(l.securityHubActionFailed), findsOneWidget);
    expect(find.textContaining('SERVER RAW PASSKEY TEXT'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('typed passkey errors use localized copy in Slovene',
      (tester) async {
    final provider = _provider(
      const [],
      add: (_) async => throw const PasskeyAppException(
        PasskeyErrorCode.duplicateCredential,
        'SERVER SAYS DUPLICATE CREDENTIAL',
      ),
    );
    addTearDown(provider.dispose);
    final gate = _Gate(true);
    addTearDown(gate.dispose);
    final l = await _open(tester, provider, gate: gate, language: 'sl');
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.securityHubAddAccountPasskey));
    await tester.pumpAndSettle();

    expect(find.text(l.securityHubPasskeyAlreadyRegistered), findsOneWidget);
    expect(find.textContaining('SERVER SAYS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('passkey status failure is announced as a live error',
      (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    final provider = _failing(() => throw TimeoutException('no server text'));
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);
    final error = find.widgetWithText(KubusProblemLine, l.commonDidNotLoad);

    expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
    expect(tester.takeException(), isNull);
    semanticsHandle.dispose();
  });

  test('an account switch during held local verification skips the service',
      () async {
    final verification = Completer<bool>();
    var adds = 0;
    final provider = _provider(const [], add: (_) async {
      adds++;
    });
    addTearDown(provider.dispose);
    await pumpEventQueue();

    final operation = provider.add(
      'This device',
      verifyLocal: () => verification.future,
    );
    expect(provider.isBusy, isTrue);
    provider.bindAccount(
      accountId: 'other',
      isSignedIn: true,
      hasAccountToken: true,
    );
    verification.complete(true);

    expect(await operation, isFalse);
    expect(adds, 0);
    expect(provider.isBusy, isFalse);
  });

  test('two add taps reserve one verification and make one service call',
      () async {
    final verification = Completer<bool>();
    var verifications = 0;
    var adds = 0;
    final provider = _provider(const [], add: (_) async => adds++);
    addTearDown(provider.dispose);
    await pumpEventQueue();

    final first = provider.add('This device', verifyLocal: () {
      verifications++;
      return verification.future;
    });
    final second = await provider.add('This device', verifyLocal: () async {
      verifications++;
      return true;
    });
    expect(second, isFalse);
    expect(verifications, 1);

    verification.complete(true);
    expect(await first, isTrue);
    expect(adds, 1);
  });

  test('two remove taps reserve the confirmation and remove once', () async {
    final confirmation = Completer<bool>();
    var confirmations = 0;
    var verifications = 0;
    var removes = 0;
    final provider = _provider(
      [_passkey('one', 'This device', 'account_sign_in')],
      remove: (_) async {
        removes++;
      },
    );
    addTearDown(provider.dispose);
    await pumpEventQueue();

    final first = provider.remove('one', confirm: () {
      confirmations++;
      return confirmation.future;
    }, verifyLocal: () async {
      verifications++;
      return true;
    });
    final second = await provider.remove(
      'one',
      confirm: () async {
        confirmations++;
        return true;
      },
      verifyLocal: () async {
        verifications++;
        return true;
      },
    );
    expect(second, isFalse);
    expect(confirmations, 1);

    confirmation.complete(true);
    expect(await first, isTrue);
    expect(verifications, 1);
    expect(removes, 1);
  });

  for (final when in ['verification', 'add', 'add with a rebind', 'remove']) {
    test('a renewed bearer during $when does not strand the change', () async {
      final api = BackendApiService();
      AccountSessionFixture.start(accountId: 'sample');
      addTearDown(AccountSessionFixture.end);
      var calls = 0;
      var reads = 0;
      late final AccountPasskeyProvider provider;
      void renew() {
        api.refreshAuthSessionForTesting(AccountSessionFixture.jwt(
            accountId: 'sample', email: 'renewed@example.test'));
        if (when == 'add with a rebind') {
          provider.bindAccount(
              accountId: 'sample',
              isSignedIn: true,
              hasAccountToken: true,
              sessionEpoch: api.authSessionEpoch);
        }
      }

      Future<void> change(String _) async {
        calls++;
        if (when != 'verification') renew();
      }

      provider = AccountPasskeyProvider(
        api: api,
        management: AccountPasskeyManagement(
          supportedOverride: true,
          statusOverride: () async {
            reads++;
            return AccountPasskeyStatus(
              passkeys: [_passkey('one', 'Phone', 'account_sign_in')],
              accountSignInReady: true,
            );
          },
          addOverride: change,
          removeOverride: change,
        ),
      )..bindAccount(
          accountId: 'sample',
          isSignedIn: true,
          hasAccountToken: true,
          sessionEpoch: api.authSessionEpoch);
      addTearDown(provider.dispose);
      await pumpEventQueue();
      final before = reads;

      Future<bool> verify() async {
        if (when == 'verification') renew();
        return true;
      }

      final ran = when == 'remove'
          ? await provider.remove('one',
              confirm: () async => true, verifyLocal: verify)
          : await provider.add('This device', verifyLocal: verify);

      expect(ran, isTrue);
      expect(calls, 1);
      expect(reads, greaterThan(before));
      expect(provider.isBusy, isFalse);
    });
  }

  test('an account switch inside the service call reports nothing', () async {
    final call = Completer<void>();
    final provider = _provider(const [], add: (_) => call.future);
    addTearDown(provider.dispose);
    await pumpEventQueue();

    final operation =
        provider.add('This device', verifyLocal: () async => true);
    await pumpEventQueue();
    provider.bindAccount(
        accountId: 'other', isSignedIn: true, hasAccountToken: true);
    provider.bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    call.complete();

    expect(await operation, isFalse);
    expect(provider.isBusy, isFalse);
  });

  test('an older list answer never replaces a newer one', () async {
    final answers = <Completer<AccountPasskeyStatus>>[];
    final provider = AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: true,
        statusOverride: () {
          answers.add(Completer<AccountPasskeyStatus>());
          return answers.last.future;
        },
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    await pumpEventQueue();
    unawaited(provider.refresh());
    await pumpEventQueue();

    answers.last.complete(AccountPasskeyStatus(
        passkeys: [_passkey('new', 'Phone', 'account_sign_in')],
        accountSignInReady: true));
    await pumpEventQueue();
    answers.first.complete(AccountPasskeyStatus.empty);
    await pumpEventQueue();

    expect(provider.passkeyCount, 1);
  });

  testWidgets('a key for both gets the ordinary remove question',
      (tester) async {
    // Removing it ends sign-in only; wallet recovery keeps its own record.
    final provider = _provider([_passkey('one', 'Phone', 'both')]);
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.accountPasskeyRemoveAction));
    await tester.pumpAndSettle();

    expect(find.text(l.securityHubRemoveAccountPasskeyBody), findsOneWidget);
    expect(find.textContaining('wallet'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed read is announced as an open row', (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    final provider = _failing(() => throw TimeoutException('offline'));
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);

    expect(tester.getSemantics(find.text(l.settingsPagePasskeys)),
        isSemantics(hasExpandedState: true, isExpanded: true));
    semanticsHandle.dispose();
  });

  // Finding 18: only "no such feature" hides the row.
  for (final (status, body) in <(int, String?)>[
    (404, null),
    (503, '{"success":false,"errorCode":"PASSKEY_FEATURE_DISABLED"}'),
  ]) {
    testWidgets('a server without passkeys ($status) offers nothing',
        (tester) async {
      final provider = _failing(() => throw BackendApiRequestException(
          statusCode: status, path: 'x', body: body));
      addTearDown(provider.dispose);
      final l = await _open(tester, provider);

      expect(find.text(l.settingsPagePasskeys), findsNothing);
      expect(provider.hasPasskeys, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (language, body) in <(String, String?)>[
    ('en', null),
    ('sl', '{"success":false,"errorCode":"AUTH_UNAVAILABLE"}'),
  ]) {
    testWidgets('a passing 503 is a failed read ($language)', (tester) async {
      final provider = _failing(() => throw BackendApiRequestException(
          statusCode: 503, path: 'x', body: body));
      addTearDown(provider.dispose);
      final l = await _open(tester, provider, language: language);

      expect(find.text(l.settingsPagePasskeys), findsOneWidget);
      expect(find.text(l.commonDidNotLoad), findsOneWidget);
      expect(find.widgetWithText(KubusFlatLink, l.commonRetry), findsOneWidget);
    });
  }

  testWidgets('Add, Remove are underlined links, Remove destructive',
      (tester) async {
    final provider = _provider([_passkey('one', 'Phone', 'account_sign_in')]);
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    final roles = KubusColorRoles.of(
        tester.element(find.text(l.accountPasskeyRemoveAction)));

    for (final (label, color) in [
      (l.securityHubAddAccountPasskey, roles.active),
      (l.accountPasskeyRemoveAction, roles.destructive),
    ]) {
      final link = find.widgetWithText(KubusFlatLink, label);
      expect(link, findsOneWidget, reason: label);
      final button = tester.widget<TextButton>(find.descendant(
          of: link, matching: find.byWidgetPredicate((w) => w is TextButton)));
      expect(button.style!.foregroundColor!.resolve({}), color, reason: label);
      expect(button.style!.textStyle!.resolve({})!.decoration,
          TextDecoration.underline);
      expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('a failed read offers another try and no Add until it works',
      (tester) async {
    var works = false;
    final provider = _failing(() =>
        works ? AccountPasskeyStatus.empty : throw TimeoutException('offline'));
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);

    expect(find.text(l.settingsPagePasskeys), findsOneWidget);
    expect(find.text(l.commonDidNotLoad), findsOneWidget);
    expect(find.text(l.securityHubAddAccountPasskey), findsNothing);

    works = true;
    await tester.tap(find.text(l.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubRegisteredCount(0)), findsOneWidget);
    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    expect(find.text(l.securityHubAddAccountPasskey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('passkey retry keeps the row inactive until the answer arrives',
      (tester) async {
    final answer = Completer<AccountPasskeyStatus>();
    var reads = 0;
    final provider = AccountPasskeyProvider(
      management: AccountPasskeyManagement(
        supportedOverride: true,
        statusOverride: () {
          reads++;
          if (reads == 1) throw TimeoutException('offline');
          return answer.future;
        },
      ),
    )..bindAccount(
        accountId: 'sample', isSignedIn: true, hasAccountToken: true);
    addTearDown(provider.dispose);
    final l = await _open(tester, provider);

    await tester.tap(find.text(l.commonRetry));
    await tester.pump();
    expect(provider.readFailed, isTrue);
    expect(provider.isLoading, isTrue);
    expect(find.text(l.settingsPagePasskeys), findsOneWidget);
    expect(find.text(l.securityHubAddAccountPasskey), findsNothing);

    answer.complete(AccountPasskeyStatus.empty);
    await tester.pumpAndSettle();
    expect(provider.readFailed, isFalse);
    expect(find.text(l.securityHubRegisteredCount(0)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('a renewed sign-in keeps the list of the same account in place',
      () async {
    final provider = _provider([_passkey('one', 'Phone', 'account_sign_in')]);
    addTearDown(provider.dispose);
    await pumpEventQueue();
    expect(provider.canManage, isTrue);

    provider.bindAccount(
        accountId: 'sample',
        isSignedIn: true,
        hasAccountToken: true,
        sessionEpoch: 2);
    expect(provider.canManage, isTrue);
    provider.bindAccount(
        accountId: 'other', isSignedIn: true, hasAccountToken: true);
    expect(provider.isOffered, isFalse);
    expect(provider.passkeys, isEmpty);
    await pumpEventQueue();
  });

  test('a switch during confirmation cannot restart enrollment', () async {
    var tries = 0;
    final provider = _provider([], add: (_) async {
      tries++;
      throw const BackendApiRequestException(
          statusCode: 401,
          path: '/api/auth/passkey/register/options',
          body: '{"errorCode":"REAUTH_REQUIRED"}');
    });
    addTearDown(provider.dispose);
    await pumpEventQueue();
    final result = await provider.add('device',
        verifyLocal: () async => true,
        confirmSignIn: () async {
          provider.bindAccount(
              accountId: 'other', isSignedIn: true, hasAccountToken: true);
          return true;
        });
    expect(result, isFalse);
    expect(tries, 1);
    expect(provider.isBusy, isFalse);
  });

  test('leaving the confirmation makes nothing and is not a failure', () async {
    var tries = 0;
    final provider = _provider([], add: (_) async {
      tries++;
      throw const BackendApiRequestException(
          statusCode: 401,
          path: '/api/auth/passkey/register/options',
          body: '{"errorCode":"REAUTH_REQUIRED"}');
    });
    addTearDown(provider.dispose);
    await pumpEventQueue();
    final result = await provider.add('device',
        verifyLocal: () async => true, confirmSignIn: () async => false);
    expect(result, isFalse);
    expect(tries, 1);
    expect(provider.isBusy, isFalse);
  });

  for (final inPrompt in [false, true]) {
    testWidgets('leaving wallet protection stops Add (in prompt $inPrompt)',
        (tester) async {
      final options = Completer<void>();
      final ceremony = _Ceremony();
      final paths = <String>[];
      final api = BackendApiService()..resetCredentialStoreForTesting();
      final gate = _Gate(true);
      addTearDown(gate.dispose);
      await settingsFixture(tester, const Size(390, 844),
          securityGateProvider: gate);
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(SettingsScreen));
      final l = AppLocalizations.of(context)!;
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/passkey/register/')) {
          paths.add(request.url.path);
          await options.future;
        }
        return jsonAnswer(200, {
          'data': {'passkeys': <Object>[]}
        });
      }));
      if (inPrompt) options.complete();
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => Provider<PasskeyProtectionService>.value(
          value: ceremony,
          child: const WalletBackupProtectionScreen(),
        ),
      )));
      await tester.pumpAndSettle();
      final add = find.text(l.securityHubAddAccountPasskey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pump();
      expect(paths, ['/api/auth/passkey/register/options']);
      expect(ceremony.prompts, inPrompt ? 1 : 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(WalletBackupProtectionScreen), findsNothing);
      if (!inPrompt) options.complete();
      ceremony.answer.complete({'id': 'sample'});
      await tester.pumpAndSettle();
      expect(api.authAccountKey, 'sample');
      expect(ceremony.prompts, inPrompt ? 1 : 0);
      expect(paths, ['/api/auth/passkey/register/options']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('leaving Settings stops Add (in prompt $inPrompt)',
        (tester) async {
      final options = Completer<void>();
      final ceremony = _Ceremony();
      final paths = <String>[];
      final api = BackendApiService()..resetCredentialStoreForTesting();
      final provider = _provider([], add: (label) async {
        await ceremony.registerAccountPasskey(api: api, deviceLabel: label);
      });
      addTearDown(provider.dispose);
      final l = await _open(tester, provider, gate: _Gate(true));
      api.setHttpClient(MockClient((request) async {
        if (request.url.path.contains('/passkey/register/')) {
          paths.add(request.url.path);
          await options.future;
        }
        return jsonAnswer(200, {'data': <String, dynamic>{}});
      }));
      if (inPrompt) options.complete();
      await tester.tap(find.text(l.settingsPagePasskeys));
      await tester.pumpAndSettle();
      final add = find.text(l.securityHubAddAccountPasskey);
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pump();
      expect(provider.isBusy, isTrue);
      expect(paths, ['/api/auth/passkey/register/options']);
      expect(ceremony.prompts, inPrompt ? 1 : 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(add, findsNothing);
      if (!inPrompt) options.complete();
      ceremony.answer.complete({'id': 'sample'});
      await tester.pumpAndSettle();
      expect(ceremony.prompts, inPrompt ? 1 : 0);
      expect(paths, ['/api/auth/passkey/register/options']);
      expect(provider.isBusy, isFalse);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('an old sign-in is confirmed once, then the passkey is made',
      (tester) async {
    var tries = 0;
    final provider = _provider([], add: (_) async {
      if (++tries == 1) {
        throw const BackendApiRequestException(
            statusCode: 401,
            path: '/api/auth/passkey/register/options',
            body: '{"errorCode":"REAUTH_REQUIRED"}');
      }
    });
    addTearDown(provider.dispose);
    final l = await _open(tester, provider, gate: _Gate(true));
    DeviceIdentityService.instance = DeviceIdentityService();
    BackendApiService().resetCredentialStoreForTesting();
    AccountSessionFixture.start(accountId: 'sample');
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('secure_account_email', 'person@example.test');
    await preferences.setString(
        'secure_account_status_cache_v1', confirmationStatus());
    BackendApiService().setHttpClient(MockClient((request) async => jsonAnswer(
          200,
          {
            'success': true,
            'data': {
              'token': AccountSessionFixture.jwt(accountId: 'sample'),
              'user': {'id': 'sample'},
            },
          },
        )));

    await tester.tap(find.text(l.settingsPagePasskeys));
    await tester.pumpAndSettle();
    final add = find.text(l.securityHubAddAccountPasskey);
    await tester.ensureVisible(add);
    await tester.tap(add);
    await confirmWithPassword(tester);

    expect(tries, 2);
    expect(find.text(l.securityHubAccountPasskeyAdded), findsOneWidget);
  });
}
