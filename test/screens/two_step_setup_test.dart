import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/security/two_step_manage_screen.dart';
import 'package:art_kubus/screens/security/two_step_setup_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:kubus_web3_runtime/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/two_factor_answers.dart';

/// Made-up values only.
const String _secret = 'MADEUPSECRETAAAA';
const String _link = 'otpauth://totp/art.kubus:sample?secret=$_secret';
const List<String> _codes = ['AAAAA-11111', 'BBBBB-22222'];

String _session() {
  String part(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({
        'id': 'sample',
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      })}.x';
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late List<String> paths;
  late List<Map<String, dynamic>> bodies;
  late Map<String, http.Response Function()> answers;
  late List<String> copied;
  late List<String> copiedSensitive;
  const clipboardChannel = MethodChannel('art.kubus/clipboard');
  const screenChannel = MethodChannel('art.kubus/secure_screen');
  late List<bool> secured;

  /// While set, the server's answers wait for it.
  Completer<void>? held;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    installEmptySecureStorage();
    DeviceIdentityService.instance = DeviceIdentityService();
    final api = BackendApiService();
    api.resetCredentialStoreForTesting();
    paths = [];
    bodies = [];
    copied = [];
    copiedSensitive = [];
    secured = [];
    held = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(screenChannel,
        (call) async {
      secured.add(call.arguments as bool);
      return null;
    });
    // Android (the test platform) copies secrets through the app's own channel.
    binding.defaultBinaryMessenger.setMockMethodCallHandler(clipboardChannel,
        (call) async {
      copied.add(call.arguments as String);
      copiedSensitive.add(call.arguments as String);
      return null;
    });
    answers = {
      '/api/auth/two-factor/setup': () => jsonAnswer(200, {
            'success': true,
            'data': {'secret': _secret, 'otpauthUri': _link},
          }),
      '/api/auth/two-factor/enable': () => jsonAnswer(200, {
            'success': true,
            'data': {'enabled': true, 'recoveryCodes': _codes},
          }),
    };
    api.setHttpClient(MockClient((request) async {
      final path = request.url.path;
      final answer = answers[path];
      if (answer == null) return jsonAnswer(404, {'success': false});
      paths.add(path);
      bodies.add(request.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(request.body) as Map<String, dynamic>);
      await held?.future;
      return answer();
    }));
    api.setAuthTokenForTesting(_session());
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      if (call.method == 'Clipboard.getData') {
        return {'text': copied.isEmpty ? '' : copied.last};
      }
      return null;
    });
  });

  Future<AppLocalizations> open(WidgetTester tester, Widget page,
      {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(Navigator).first))!;
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> toKey(WidgetTester tester, AppLocalizations l) async {
    await tester.enterText(
        find.byKey(const ValueKey('two_step_password')), 'made-up-password');
    await tester.pumpAndSettle();
    await press(tester, find.text(l.commonContinue));
  }

  testWidgets('password, key and code lead to the recovery codes',
      (tester) async {
    Uri? launched;
    final l = await open(tester, TwoStepSetupScreen(launch: (uri) async {
      launched = uri;
      return false;
    }));
    expect(find.text(l.twoStepProtectsNote), findsOneWidget);
    expect(find.text(l.twoStepSetupOldAppsWarning), findsOneWidget);

    await toKey(tester, l);

    expect(bodies.single['password'], 'made-up-password');
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('MADE UPSE CRET AAAA'), findsOneWidget);
    await press(tester, find.text(l.twoStepSetupShowQr));
    expect(find.byType(QrImageView), findsOneWidget);
    await press(tester, find.text(l.twoStepSetupOpenApp));
    expect(launched.toString(), _link);
    expect(find.text(l.twoStepSetupNoAppFound), findsOneWidget);
    await press(tester, find.text(l.twoStepSetupCopyKey));
    expect(copied.single, _secret);
    expect(copiedSensitive.single, _secret);

    final field = find.byKey(const ValueKey('two_step_code_field'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '123456');
    await tester.pumpAndSettle();

    expect(bodies.last['code'], '123456');
    expect(find.text(l.twoStepRecoveryCodesBody), findsOneWidget);
    expect(find.text(_codes.join('\n')), findsOneWidget);
    expect(find.textContaining('MADE UPSE'), findsNothing);
    // The codes are a new page: it opens at its top, not where the key was.
    expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        0);
    expect(tester.getTopLeft(find.byType(KubusSquareTitle)).dy,
        greaterThanOrEqualTo(0));
    // The clipboard is cleared a minute after the copy.
    await tester.pump(const Duration(seconds: 61));
  });

  for (final size in const [Size(390, 1600), Size(1280, 1600)]) {
    for (final regenerate in const [false, true]) {
      for (final answered in const [false, true]) {
        testWidgets(
            'Back before the next frame keeps the codes '
            '(${size.width}, new codes $regenerate, answered $answered)',
            (tester) async {
          answers['/api/auth/two-factor/recovery-codes'] =
              () => jsonAnswer(200, {
                    'data': {'recoveryCodes': _codes}
                  });
          final l = await open(
              tester,
              regenerate
                  ? const TwoStepManageScreen(task: TwoStepTask.newCodes)
                  : const TwoStepSetupScreen(),
              size: size);
          if (!regenerate) await toKey(tester, l);
          final field = find.byKey(const ValueKey('two_step_code_field'));
          await tester.tap(field);
          await tester.pump();
          final answer = held = Completer<void>();
          await tester.enterText(field, '123456');
          if (regenerate) {
            await tester.pump();
            await tester.tap(find.text(l.commonContinue));
          }
          if (answered) {
            await tester.idle();
            answer.complete();
            await tester.idle();
          }
          await tester.tap(find.byKey(const Key('page_back')));
          await tester.pump(const Duration(seconds: 1));
          if (!answered) answer.complete();
          await tester.pumpAndSettle();

          expect(find.text(_codes.join('\n')), findsOneWidget);
          await tester.tap(find.byKey(const Key('page_back')));
          await tester.pumpAndSettle();
          expect(find.text(l.twoStepRecoveryCodesLeaveTitle), findsOneWidget);
        });
      }
    }
  }

  testWidgets('leaving the codes asks first until they are saved',
      (tester) async {
    final shared = <String>[];
    final l = await open(
        tester, TwoStepSetupScreen(share: (text) async => shared.add(text)));
    await toKey(tester, l);
    final field = find.byKey(const ValueKey('two_step_code_field'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '123456');
    await tester.pumpAndSettle();

    KubusCheckRow tick() =>
        tester.widget<KubusCheckRow>(find.byType(KubusCheckRow));
    expect(tick().onChanged, isNull);
    await press(tester, find.text(l.commonDone));
    expect(find.text(l.twoStepRecoveryCodesLeaveTitle), findsOneWidget);
    await press(tester, find.text(l.commonCancel));
    // The system's back asks the same question.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(l.twoStepRecoveryCodesLeaveTitle), findsOneWidget);
    await press(tester, find.text(l.commonCancel));

    await press(tester, find.text(l.twoStepRecoveryCodesShare));
    expect(shared.single, _codes.join('\n'));
    expect(tick().onChanged, isNotNull);
    await press(tester, find.byType(KubusCheckRow));
    await press(tester, find.text(l.commonDone));
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('copying all the codes also unlocks the tick', (tester) async {
    final l = await open(tester, const TwoStepSetupScreen());
    await toKey(tester, l);
    final field = find.byKey(const ValueKey('two_step_code_field'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '123456');
    await tester.pumpAndSettle();

    await press(tester, find.text(l.twoStepRecoveryCodesCopyAll));

    expect(copied.single, _codes.join('\n'));
    expect(tester.widget<KubusCheckRow>(find.byType(KubusCheckRow)).onChanged,
        isNotNull);
    // The clipboard is cleared a minute after the copy.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('the app name in the heading is set as the wordmark',
      (tester) async {
    final l = await open(tester, const TwoStepSetupScreen());
    await toKey(tester, l);

    final heading = tester.widget<Text>(find.byWidgetPredicate((widget) =>
        widget is Text &&
        widget.textSpan?.toPlainText() == l.twoStepSetupScanTitle));
    final italic = <String>[];
    heading.textSpan!.visitChildren((span) {
      if (span is TextSpan && span.style?.fontStyle == FontStyle.italic) {
        italic.add(span.text ?? '');
      }
      return true;
    });
    expect(italic, ['kubus']);
  });

  testWidgets('a wrong password stays on the first step, sent once',
      (tester) async {
    answers['/api/auth/two-factor/setup'] =
        () => jsonAnswer(401, {'success': false, 'errorCode': 'REAUTH_FAILED'});
    final l = await open(tester, const TwoStepSetupScreen());

    await toKey(tester, l);

    expect(find.text(l.twoStepWrongPassword), findsOneWidget);
    expect(paths, hasLength(1));
    expect(BackendApiService().hasAuthSession, isTrue);
  });

  testWidgets('a wide screen shows the QR code at once', (tester) async {
    final l = await open(tester, const TwoStepSetupScreen(),
        size: const Size(1440, 900));

    await toKey(tester, l);

    expect(find.byType(QrImageView), findsOneWidget);
  });

  testWidgets('turning off takes the password and a code, on the button',
      (tester) async {
    answers['/api/auth/two-factor/disable'] =
        () => jsonAnswer(200, {'success': true, 'data': {}});
    final l = await open(
        tester, const TwoStepManageScreen(task: TwoStepTask.turnOff));

    await tester.enterText(
        find.byKey(const ValueKey('two_step_password')), 'made-up-password');
    await tester.enterText(
        find.byKey(const ValueKey('two_step_code_field')), '123456');
    await tester.pumpAndSettle();
    expect(paths, isEmpty);
    await press(tester, find.text(l.securityHubTwoStepTurnOffAction));

    expect(bodies.single, {'password': 'made-up-password', 'code': '123456'});
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('turning off takes a recovery code instead', (tester) async {
    answers['/api/auth/two-factor/disable'] =
        () => jsonAnswer(200, {'success': true, 'data': {}});
    final l = await open(
        tester, const TwoStepManageScreen(task: TwoStepTask.turnOff));

    await press(tester, find.text(l.twoStepChallengeUseRecoveryCode));
    await tester.enterText(
        find.byKey(const ValueKey('two_step_password')), 'made-up-password');
    await tester.enterText(
        find.byKey(const ValueKey('two_step_recovery_field')), 'aaaaa-11111');
    await tester.pumpAndSettle();
    await press(tester, find.text(l.securityHubTwoStepTurnOffAction));

    expect(bodies.single['recoveryCode'], 'AAAAA11111');
    expect(bodies.single.containsKey('code'), isFalse);
  });

  testWidgets('the sheet is a centred dialog on desktop; Escape cancels',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'secure_account_email': 'person@example.test',
      'secure_account_status_cache_v1': confirmationStatus(),
    });
    answers['/api/auth/two-factor/recovery-codes'] = () => reauthRequired();
    final l = await open(
        tester, const TwoStepManageScreen(task: TwoStepTask.newCodes),
        size: const Size(1440, 900));
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.enterText(
        find.byKey(const ValueKey('two_step_code_field')), '123456');
    await settle();
    await tester.tap(find.text(l.commonContinue));
    await settle();

    final sheet = find.byType(RecentSignInSheet);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    final panel = find
        .descendant(of: find.byType(Dialog), matching: find.byType(Material))
        .first;
    expect(tester.getCenter(panel).dx, 720);
    expect(tester.getCenter(panel).dy, closeTo(450, 1));
    final edge =
        tester.getTopLeft(find.byKey(const ValueKey('reauth_password'))).dx;
    for (final text in [l.reauthSheetOtherAction, l.commonCancel]) {
      expect(tester.getTopLeft(find.text(text)).dx, edge);
    }
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
        focused.findAncestorWidgetOfExactType<RecentSignInSheet>(), isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle();
    expect(sheet, findsNothing);
    // Leaving is a choice, not a failure.
    expect(find.text(l.reauthSheetFailed), findsNothing);
  });

  Future<void> settleSheet(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  final codeField = find.byKey(const ValueKey('two_step_code_field'));

  testWidgets(
      'same account rotation during submission leaves management usable',
      (tester) async {
    answers['/api/auth/two-factor/recovery-codes'] = () {
      BackendApiService().refreshAuthSessionForTesting(_session());
      return jsonAnswer(200, {
        'data': {'recoveryCodes': _codes}
      });
    };
    final l = await open(
        tester, const TwoStepManageScreen(task: TwoStepTask.newCodes));
    await tester.enterText(codeField, '123456');
    await tester.pumpAndSettle();
    await press(tester, find.text(l.commonContinue));
    expect(find.text(_codes.join('\n')), findsOneWidget);
  });

  testWidgets('after a new sign-in the new codes ask for a new code',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'secure_account_email': 'person@example.test',
      'secure_account_status_cache_v1': confirmationStatus(),
    });
    var tries = 0;
    final used = <String>{};
    String lastCode() => bodies.last['code'] as String;
    answers['/api/auth/two-factor/recovery-codes'] = () {
      if (++tries == 1) return reauthRequired();
      // A code the sign-in used, or an older one, is refused.
      return used.contains(lastCode())
          ? jsonAnswer(
              401, {'success': false, 'errorCode': 'TWO_FACTOR_CODE_INVALID'})
          : jsonAnswer(200, {
              'success': true,
              'data': {'recoveryCodes': _codes},
            });
    };
    answers['/api/auth/login/email'] = () => twoFactorChallenge();
    answers['/api/auth/two-factor/sign-in'] = () {
      used.addAll(['123456', lastCode()]);
      return jsonAnswer(200, {
        'success': true,
        'data': {
          'token': _session(),
          'user': {'id': 'sample'},
        },
      });
    };
    final l = await open(
        tester, const TwoStepManageScreen(task: TwoStepTask.newCodes));

    await tester.enterText(codeField, '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.commonContinue));
    await settleSheet(tester);
    await tester.enterText(
        find.byKey(const ValueKey('reauth_password')), 'made-up-password');
    await settleSheet(tester);
    await tester.tap(find.text(l.reauthSheetPasswordAction));
    await settleSheet(tester);
    await tester.enterText(codeField.last, '654321');
    await settleSheet(tester);

    expect(tries, 1);
    expect(find.text(l.twoStepNewCodeAfterSignIn), findsOneWidget);
    expect(find.byType(KubusProblemLine), findsNothing);
    expect(tester.widget<TextField>(codeField).controller!.text, isEmpty);

    await tester.enterText(codeField, '222222');
    await tester.pumpAndSettle();
    await press(tester, find.text(l.commonContinue));
    expect(find.text(_codes.join('\n')), findsOneWidget);
  });

  /// Another account takes the session, by whatever route.
  Future<void> switchAccount(WidgetTester tester) async {
    await BackendApiService().clearAuth();
    await tester.pumpAndSettle();
  }

  testWidgets('the setup key goes when the account changes', (tester) async {
    final l = await open(tester, const TwoStepSetupScreen());
    await toKey(tester, l);

    await switchAccount(tester);

    expect(find.byType(TwoStepSetupScreen), findsNothing);
    expect(find.textContaining('MADE'), findsNothing);
  });

  testWidgets('the recovery codes go when the account changes', (tester) async {
    answers['/api/auth/two-factor/recovery-codes'] = () => jsonAnswer(200, {
          'success': true,
          'data': {'recoveryCodes': _codes},
        });
    await open(tester, const TwoStepManageScreen(task: TwoStepTask.newCodes));
    await tester.enterText(codeField, '123456');
    await tester.pumpAndSettle();
    await press(
        tester,
        find.text(AppLocalizations.of(
                tester.element(find.byType(TwoStepManageScreen)))!
            .commonContinue));
    expect(find.text(_codes.join('\n')), findsOneWidget);

    await switchAccount(tester);

    expect(find.byType(TwoStepManageScreen), findsNothing);
    expect(find.text(_codes.join('\n')), findsNothing);
  });

  for (final replaced in [false, true]) {
    testWidgets(
        'the copied key is cleared after a minute'
        '${replaced ? ' only while it is still there' : ''}', (tester) async {
      final l = await open(tester, const TwoStepSetupScreen());
      await toKey(tester, l);

      await press(tester, find.text(l.twoStepSetupCopyKey));
      expect(copied.last, _secret);
      expect(find.text(l.twoStepClipboardNoteWhileOpen), findsOneWidget);
      if (replaced) copied.add('something else');
      await tester.pump(const Duration(seconds: 61));

      expect(copied.last, replaced ? 'something else' : '');
    });
  }

  testWidgets('a key still behind another app is cleared on return',
      (tester) async {
    final l = await open(tester, const TwoStepSetupScreen());
    await toKey(tester, l);
    await press(tester, find.text(l.twoStepSetupCopyKey));
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(seconds: 61));
    expect(copied.last, _secret, reason: 'not readable while behind');

    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(copied.last, '');
  });

  for (final (reason, text) in [
    ('no_verified_email', 'securityHubTwoStepNeedsEmail'),
    ('no_password', 'securityHubTwoStepNeedsPassword'),
    ('password_too_new', 'securityHubTwoStepPasswordTooNew'),
  ]) {
    testWidgets('not eligible ($reason) is said in its own words',
        (tester) async {
      answers['/api/auth/two-factor/setup'] = () => jsonAnswer(403, {
            'success': false,
            'errorCode': 'TWO_FACTOR_NOT_ELIGIBLE',
            'reason': reason,
            'eligibleAt': '2027-01-04T10:00:00Z',
          });
      final l = await open(tester, const TwoStepSetupScreen());
      await toKey(tester, l);

      final expected = switch (text) {
        'securityHubTwoStepNeedsEmail' => l.securityHubTwoStepNeedsEmail,
        'securityHubTwoStepNeedsPassword' => l.securityHubTwoStepNeedsPassword,
        _ => l.securityHubTwoStepPasswordTooNew('4 Jan 2027'),
      };
      expect(find.text(expected), findsOneWidget);
    });
  }

  // Finding 10: also while the password is typed.
  testWidgets('the screen is secure from the password until it goes',
      (tester) async {
    final l = await open(tester, const TwoStepSetupScreen());
    expect(secured, [true]);
    await toKey(tester, l);
    expect(secured, [true]);
    final field = find.byKey(const ValueKey('two_step_code_field'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '123456');
    await tester.pumpAndSettle();
    expect(secured, [true], reason: 'still on for the codes');

    await press(tester, find.text(l.twoStepRecoveryCodesCopyAll));
    await press(tester, find.byType(KubusCheckRow));
    await press(tester, find.text(l.commonDone));

    expect(find.byType(TwoStepSetupScreen), findsNothing);
    expect(secured, [true, false]);
    await tester.pump(const Duration(seconds: 61));
  });

  for (final task in TwoStepTask.values) {
    testWidgets('the $task page is secure while it stands', (tester) async {
      final l = await open(tester, TwoStepManageScreen(task: task));
      expect(secured, [true]);
      await tester.tap(find.byTooltip(l.commonBack));
      await tester.pumpAndSettle();
      expect(secured, [true, false]);
    });
  }

  testWidgets('leaving the upper secure page keeps the lower one protected',
      (tester) async {
    await open(tester, const TwoStepSetupScreen());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) =>
            const TwoStepManageScreen(task: TwoStepTask.newCodes))));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(secured, [true]);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(secured, [true, false]);
  });

  testWidgets('the key and the codes cannot be selected', (tester) async {
    final l = await open(tester, const TwoStepSetupScreen());
    await toKey(tester, l);
    expect(find.byType(SelectableText), findsNothing);
    final field = find.byKey(const ValueKey('two_step_code_field'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '123456');
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('two_step_recovery_codes')), findsOneWidget);
    expect(find.byType(SelectionArea), findsNothing);
  });

  testWidgets('on iOS the clipboard is not read, and the line says so',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      var reads = 0;
      binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        if (call.method == 'Clipboard.getData') reads++;
        return null;
      });
      final l = await open(tester, const TwoStepSetupScreen());
      await toKey(tester, l);

      await press(tester, find.text(l.twoStepSetupCopyKey));
      await tester.pump(const Duration(seconds: 61));

      expect(reads, 0);
      expect(copiedSensitive, [_secret]);
      // Finding 16: the pasteboard item expires by itself on iOS.
      expect(find.text(l.twoStepClipboardNote), findsOneWidget);
      expect(find.text(l.twoStepClipboardNoteWeb), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
