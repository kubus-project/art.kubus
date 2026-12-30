import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/utils/kubus_date_format.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/two_factor_answers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sent = <Map<String, dynamic>>[];
  late Future<http.Response> Function() answer;
  Map<String, dynamic>? result;
  var closed = false;

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({});
    DeviceIdentityService.instance = DeviceIdentityService();
    sent.clear();
    result = null;
    closed = false;
    answer = () async => signInSuccess();
    BackendApiService()
      // A write left by an earlier test belongs to that test's fake clock.
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(MockClient((request) {
        sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        return answer();
      }));
  });
  tearDown(() => BackendApiService().setAuthTokenForTesting(null));

  Future<AppLocalizations> open(
    WidgetTester tester, {
    Set<String> methods = const {'totp', 'recovery_code'},
    int? resetDelayHours,
    Map<String, dynamic> recovery = const {},
  }) async {
    await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<LocaleProvider>(
              create: (_) => LocaleProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showTwoFactorChallenge(
                    context,
                    TwoFactorRequiredException(
                      pendingToken: samplePendingToken,
                      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
                      firstFactor: TwoFactorFirstFactor.email,
                      methods: methods,
                      resetDelayHours: resetDelayHours,
                      recovery: recovery,
                    ),
                  );
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(Scaffold).last))!;
  }

  final field = find.byType(TextField);
  TextField input(WidgetTester tester) => tester.widget<TextField>(field);
  String typed(WidgetTester tester) => input(tester).controller!.text;
  Future<void> press(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  testWidgets('one numeric field that asks for the one-time code',
      (tester) async {
    final l = await open(tester);

    expect(field, findsOneWidget);
    expect(input(tester).keyboardType, TextInputType.number);
    expect(input(tester).autofillHints, [AutofillHints.oneTimeCode]);
    expect(input(tester).autofocus, isTrue);
    expect(tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title,
        l.twoStepChallengeHeading);
    expect(find.byKey(const ValueKey('two_step_cell_5')), findsOneWidget);
    expect(find.text(l.twoStepChallengeBody), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(tester.getSemantics(field).label, contains(l.twoStepChallengeBody));
    semantics.dispose();
    expect(sent, isEmpty);
  });

  testWidgets('the sixth digit sends, and a pasted space is accepted',
      (tester) async {
    await open(tester);

    await type(tester, '12345');
    expect(sent, isEmpty);
    await type(tester, '123 456');

    expect(sent.single['code'], '123456');
    expect(closed, isTrue);
    expect((result!['data'] as Map)['user'], isNotNull);
  });

  testWidgets('a wrong code empties the cells and is said under them',
      (tester) async {
    answer = () async => jsonAnswer(
        400, {'errorCode': 'TWO_FACTOR_CODE_INVALID', 'attemptsRemaining': 1});
    final l = await open(tester);

    await type(tester, '000000');

    final message = find.text(l.twoStepCodeInvalid(1));
    expect(message, findsOneWidget);
    expect(typed(tester), isEmpty);
    expect(input(tester).focusNode!.hasFocus, isTrue);
    final cells = find.byKey(const ValueKey('two_step_cell_0'));
    expect(tester.getTopLeft(message).dy,
        greaterThan(tester.getBottomLeft(cells).dy));
    final line =
        find.ancestor(of: message, matching: find.byType(KubusProblemLine));
    expect(tester.getTopLeft(line).dx, tester.getTopLeft(cells).dx);
    expect(tester.getTopLeft(find.text(l.twoStepChallengeUseRecoveryCode)).dx,
        tester.getTopLeft(cells).dx);
    final semantics = tester.ensureSemantics();
    expect(tester.getSemantics(line).flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
    await type(tester, '000001');
    expect(sent, hasLength(2));
  });

  for (final reduced in [false, true]) {
    testWidgets(
        'the cells shake once for a wrong code, not with reduced motion '
        '($reduced)', (tester) async {
      answer =
          () async => jsonAnswer(400, {'errorCode': 'TWO_FACTOR_CODE_INVALID'});
      if (reduced) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await open(tester);
      final cell = find.byKey(const ValueKey('two_step_cell_0'));
      final rest = tester.getTopLeft(cell).dx;

      await tester.enterText(field, '000000');
      var moved = 0.0;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        moved = math.max(moved, (tester.getTopLeft(cell).dx - rest).abs());
      }

      expect(moved, reduced ? 0 : inInclusiveRange(2, 8));
      expect(tester.getTopLeft(cell).dx, rest);
    });
  }

  for (final (seconds, minutes, hours) in [
    (840, 14, null),
    (86400, null, 24)
  ]) {
    testWidgets('a lock of $seconds seconds is named once', (tester) async {
      answer = () async => jsonAnswer(429, {
            'errorCode': 'TWO_FACTOR_LOCKED',
            'retryAfterSeconds': seconds,
            'recoveryCodeAllowed': false,
          });
      final l = await open(tester);

      await type(tester, '000000');

      final message = find.text(minutes != null
          ? l.twoStepLockedMinutes(minutes)
          : l.twoStepLockedHours(hours!));
      expect(message, findsOneWidget);
      expect(find.text(l.twoStepLockedUseRecoveryCode), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(message, findsOneWidget);
      await type(tester, '000000');
      await press(tester, l.commonContinue);
      await tester.pump();
      expect(sent, hasLength(1));
    });
  }

  testWidgets('a known device may still use a recovery code', (tester) async {
    answer = () async => jsonAnswer(429, {
          'errorCode': 'TWO_FACTOR_LOCKED',
          'retryAfterSeconds': 900,
          'recoveryCodeAllowed': true,
        });
    final l = await open(tester);
    await type(tester, '000000');
    expect(find.text(l.twoStepLockedUseRecoveryCode), findsOneWidget);

    await press(tester, l.twoStepChallengeUseRecoveryCode);
    await tester.pumpAndSettle();
    answer = () async => signInSuccess();
    await type(tester, 'aaaaa-11111');
    await press(tester, l.commonContinue);
    await tester.pumpAndSettle();

    expect(sent.last['recoveryCode'], 'AAAAA11111');
    expect(closed, isTrue);
  });

  testWidgets('the recovery field takes a code with a hyphen or spaces',
      (tester) async {
    final l = await open(tester);
    await press(tester, l.twoStepChallengeUseRecoveryCode);
    await tester.pumpAndSettle();

    expect(input(tester).textCapitalization, TextCapitalization.characters);
    expect(input(tester).autocorrect, isFalse);
    expect(input(tester).enableSuggestions, isFalse);
    expect(input(tester).keyboardType, TextInputType.text);
    await type(tester, ' abcde 12345 ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(sent.single['recoveryCode'], 'ABCDE12345');
  });

  testWidgets('without the authenticator it opens on the recovery code',
      (tester) async {
    final l = await open(tester, methods: const {'recovery_code'});

    expect(find.text(l.twoStepAuthenticatorUnavailable), findsOneWidget);
    expect(input(tester).keyboardType, TextInputType.text);
    expect(find.text(l.twoStepChallengeUseApp), findsNothing);
  });

  testWidgets('a code the server cannot check leads to the recovery code',
      (tester) async {
    answer =
        () async => jsonAnswer(503, {'errorCode': 'TWO_FACTOR_UNAVAILABLE'});
    final l = await open(tester);

    await type(tester, '000000');

    expect(find.text(l.twoStepAuthenticatorUnavailable), findsOneWidget);
    expect(input(tester).keyboardType, TextInputType.text);
    expect(typed(tester), isEmpty);
  });

  testWidgets('an expired sign-in says so and offers only the way back',
      (tester) async {
    answer = () async =>
        jsonAnswer(401, {'errorCode': 'TWO_FACTOR_PENDING_EXPIRED'});
    final l = await open(tester);

    await type(tester, '000000');

    expect(find.text(l.twoStepPendingExpired), findsOneWidget);
    expect(field, findsNothing);
    // One Back per page (finding 20).
    expect(find.text(l.commonBack), findsNothing);
    expect(find.byTooltip(l.commonBack), findsOneWidget);
    await tester.tap(find.byTooltip(l.commonBack));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
  });

  testWidgets('offline keeps the code, and a second try works', (tester) async {
    answer = () async => throw http.ClientException('no network');
    final l = await open(tester);

    await type(tester, '000000');

    expect(find.text(l.stateNetworkDescription), findsOneWidget);
    expect(typed(tester), '000000');
    answer = () async => signInSuccess();
    await press(tester, l.commonContinue);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('one request while the first is running', (tester) async {
    final held = Completer<http.Response>();
    answer = () => held.future;
    await open(tester);

    await tester.enterText(field, '000000');
    await tester.pump();
    await tester.enterText(field, '000001');
    await tester.pump();

    expect(sent, hasLength(1));
    held.complete(signInSuccess());
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('a method this version does not know asks for an update',
      (tester) async {
    await open(tester, methods: const {'email_reset'});
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;

    expect(find.byType(TwoFactorChallengeScreen), findsNothing);
    expect(find.text(l.authTwoStepNeedsUpdate), findsOneWidget);
    expect(closed, isTrue);
    expect(result, isNull);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final l = await open(tester);

    final other = find.text(l.twoStepChallengeUseRecoveryCode);
    await tester.ensureVisible(other);
    await tester.pumpAndSettle();
    await tester.tap(other);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a lost phone offers a recovery code first, then the reset',
      (tester) async {
    final l = await open(tester,
        methods: const {'totp', 'recovery_code', 'email_reset'},
        resetDelayHours: 48);
    expect(find.text(l.twoStepRecoveryStartAction), findsNothing);

    await press(tester, l.twoStepChallengeNoPhone);
    await tester.pumpAndSettle();

    final recovery = find.byKey(const ValueKey('two_step_recovery_field'));
    expect(recovery, findsOneWidget);
    expect(find.text(l.twoStepRecoveryBody(48)), findsOneWidget);
    expect(tester.getTopLeft(find.text(l.twoStepRecoveryTitle)).dy,
        greaterThan(tester.getTopLeft(recovery).dy));
    expect(sent, isEmpty);

    answer = () async => jsonAnswer(202, {
          'success': true,
          'data': {
            'requestedAt': '2027-01-01T10:00:00Z',
            'availableAt': '2027-01-04T10:00:00Z',
            'expiresAt': '2027-01-05T10:00:00Z',
          },
        });
    await press(tester, l.twoStepRecoveryStartAction);
    await tester.pumpAndSettle();

    expect(sent.single.keys, ['pendingToken']);
    expect(find.text(l.twoStepRecoveryHowToCancel), findsOneWidget);
    expect(find.text(l.twoStepRecoveryStartAction), findsNothing);
    // Lead ruling 7: a waiting request may always be tried; the server decides.
    expect(find.text(l.twoStepRecoveryCompleteAction), findsOneWidget);
  });

  testWidgets('without the number the wait is said without one',
      (tester) async {
    final l = await open(tester,
        methods: const {'totp', 'recovery_code', 'email_reset'});

    await press(tester, l.twoStepChallengeNoPhone);
    await tester.pumpAndSettle();

    expect(find.text(l.twoStepRecoveryBodyDays), findsOneWidget);
    expect(find.textContaining('72'), findsNothing);
  });

  test('the challenge reads the waiting time when the server says it', () {
    TwoFactorRequiredException parse(Object? hours) =>
        TwoFactorRequiredException.tryParse(
            403,
            jsonEncode({
              'errorCode': 'TWO_FACTOR_REQUIRED',
              'twoFactor': {
                'pendingToken': samplePendingToken,
                if (hours != null) 'resetDelayHours': hours,
              },
            }),
            TwoFactorFirstFactor.email)!;

    expect(parse(96).resetDelayHours, 96);
    expect(parse(null).resetDelayHours, isNull);
    expect(parse(0).resetDelayHours, isNull);
    expect(parse('72').resetDelayHours, isNull);
  });

  testWidgets('a reset whose wait is over is finished here', (tester) async {
    final now = DateTime.now().toUtc();
    answer = () async => signInSuccess();
    final l = await open(tester, methods: const {
      'totp',
      'recovery_code',
      'email_reset'
    }, recovery: {
      'requestedAt': now.subtract(const Duration(days: 4)).toIso8601String(),
      'availableAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'expiresAt': now.add(const Duration(hours: 20)).toIso8601String(),
    });

    await press(tester, l.twoStepChallengeNoPhone);
    await tester.pumpAndSettle();
    await press(tester, l.twoStepRecoveryCompleteAction);
    await tester.pumpAndSettle();

    // Finishing is a sign-in, so it names the device like every sign-in.
    expect(sent.single.keys, ['pendingToken', 'device']);
    expect(closed, isTrue);
    expect((result!['data'] as Map)['user'], isNotNull);
  });

  testWidgets('on desktop the cube slides in before the page leaves',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    await open(tester);
    final cube = find.byKey(const ValueKey('two_step_waiting_cube'));
    final waiting = tester.getTopLeft(cube);

    await tester.enterText(field, '123456');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(closed, isFalse);
    expect(tester.getTopLeft(cube), isNot(waiting));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('with reduced motion the page leaves at once', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);

    await tester.enterText(field, '123456');
    await tester.pump();
    await tester.pump();

    expect(closed, isTrue);
  });

  const mail = {'totp', 'recovery_code', 'email_reset'};

  Future<AppLocalizations> startReset(WidgetTester tester) async {
    final l = await open(tester, methods: mail, resetDelayHours: 72);
    await press(tester, l.twoStepChallengeNoPhone);
    await tester.pumpAndSettle();
    await press(tester, l.twoStepRecoveryStartAction);
    return l;
  }

  for (final reset in [true, false]) {
    testWidgets('a switch closes a pending ${reset ? 'reset' : 'code'}',
        (tester) async {
      final late = Completer<http.Response>();
      answer = () => late.future;
      if (reset) {
        await startReset(tester);
      } else {
        await open(tester);
        await tester.enterText(field, '123456');
      }
      await tester.pump();
      expect(sent, hasLength(1));
      await BackendApiService()
          .setAuthToken(AccountSessionFixture.jwt(accountId: 'B'));
      late.complete(jsonAnswer(400, {'errorCode': 'TWO_FACTOR_CODE_INVALID'}));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(closed, isTrue);
      expect(result, isNull);
      expect(BackendApiService().authAccountKey, 'B');
    });
  }

  testWidgets('email reset cooldown keeps its time and unlocks the action',
      (tester) async {
    final eligibleAt = DateTime.now().add(const Duration(seconds: 3));
    answer = () async => passwordTooNew(eligibleAt);
    final l = await startReset(tester);
    await tester.pumpAndSettle();

    final message = l.securityHubTwoStepPasswordCooldown(
        KubusDateFormat.dateTime(
            tester.element(find.byType(Scaffold).last), eligibleAt));
    expect(find.text(message), findsOneWidget);
    expect(find.text(l.twoStepUnavailable), findsNothing);
    final start =
        find.widgetWithText(KubusButton, l.twoStepRecoveryStartAction);
    expect(tester.widget<KubusButton>(start).onPressed, isNull);

    await tester.pump(const Duration(seconds: 4));
    expect(tester.widget<KubusButton>(start).onPressed, isNotNull);
  });

  testWidgets('too many reset requests are said with the server\'s time only',
      (tester) async {
    answer = () async => jsonAnswer(429, {
          'errorCode': 'TWO_FACTOR_RECOVERY_LIMIT',
          'retryAfterSeconds': 7200,
        });
    final l = await startReset(tester);
    await tester.pumpAndSettle();

    final said =
        find.textContaining(l.twoStepRecoveryLimitUntil('|').split('|').first);
    expect(said, findsOneWidget);
    expect(find.textContaining('7200'), findsNothing);
    // The other way stands on the same page.
    expect(
        find.byKey(const ValueKey('two_step_recovery_field')), findsOneWidget);
  });

  testWidgets('too many reset requests without a time name no time',
      (tester) async {
    answer =
        () async => jsonAnswer(429, {'errorCode': 'TWO_FACTOR_RECOVERY_LIMIT'});
    final l = await startReset(tester);
    await tester.pumpAndSettle();

    expect(find.text(l.twoStepRecoveryLimit), findsOneWidget);
  });

  testWidgets('a start that is still sending is offered again', (tester) async {
    answer =
        () async => jsonAnswer(503, {'errorCode': 'TWO_FACTOR_UNAVAILABLE'});
    final l = await startReset(tester);
    await tester.pumpAndSettle();

    expect(find.text(l.twoStepRecoveryBusy), findsOneWidget);
    expect(find.text(l.twoStepRecoveryStartAction), findsNothing);
    answer = () async => jsonAnswer(202, {
          'success': true,
          'data': {
            'requestedAt': '2027-01-01T10:00:00Z',
            'availableAt': '2027-01-04T10:00:00Z',
            'expiresAt': '2027-01-05T10:00:00Z',
          },
        });
    await press(tester, l.commonRetry);
    await tester.pumpAndSettle();

    // The failed answer is also reported to client logs; count the starts.
    expect(
        sent.where((body) => body.containsKey('pendingToken')), hasLength(2));
    expect(find.text(l.twoStepRecoveryBusy), findsNothing);
    expect(find.text(l.twoStepRecoveryHowToCancel), findsOneWidget);
  });

  testWidgets('one start at a time: the button stays pressed', (tester) async {
    final held = Completer<http.Response>();
    answer = () => held.future;
    final l = await startReset(tester);
    await tester.pump();

    final running = find.byWidgetPredicate(
        (widget) => widget is KubusButton && widget.isLoading);
    expect(find.text(l.twoStepRecoveryStartAction), findsNothing);
    expect(running, findsOneWidget);
    await tester.tap(running);
    await tester.pump();
    expect(sent, hasLength(1));
    held.complete(jsonAnswer(429, {'errorCode': 'TWO_FACTOR_RECOVERY_LIMIT'}));
    await tester.pumpAndSettle();
  });

  testWidgets('no reset is offered when the server cannot send mail',
      (tester) async {
    final l = await open(tester);

    expect(find.text(l.twoStepChallengeNoPhone), findsNothing);
  });
  Map<String, dynamic> waiting(Duration untilAvailable) {
    final now = DateTime.now().toUtc();
    return {
      'requestedAt': now.toIso8601String(),
      'availableAt': now.add(untilAvailable).toIso8601String(),
      'expiresAt': now.add(const Duration(days: 4)).toIso8601String(),
    };
  }

  Future<AppLocalizations> toReset(
      WidgetTester tester, Duration untilAvailable) async {
    final l = await open(tester,
        methods: const {'totp', 'recovery_code', 'email_reset'},
        recovery: waiting(untilAvailable));
    await press(tester, l.twoStepChallengeNoPhone);
    await tester.pumpAndSettle();
    return l;
  }

  testWidgets('a waiting reset may be tried; the server says from when',
      (tester) async {
    answer = () async => jsonAnswer(409, {
          'success': false,
          'errorCode': 'TWO_FACTOR_RECOVERY_NOT_READY',
          'availableAt': '2027-01-04T10:00:00Z',
        });
    final l = await toReset(tester, const Duration(days: 2));

    await press(tester, l.twoStepRecoveryCompleteAction);
    await tester.pumpAndSettle();

    final date = KubusDateFormat.dateTime(
        tester.element(find.byType(Scaffold).last),
        DateTime.utc(2027, 1, 4, 10));
    expect(find.text(l.twoStepRecoveryNotReady(date)), findsOneWidget);
  });

  testWidgets('Back waits while the reset is finishing', (tester) async {
    final reply = Completer<http.Response>();
    answer = () => reply.future;
    final l = await toReset(tester, const Duration(hours: -1));

    await press(tester, l.twoStepRecoveryCompleteAction);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
    reply.complete(signInSuccess());
    await tester.pumpAndSettle();
    expect(result, isNotNull);
  });

  testWidgets('the general limiter is said as too many tries', (tester) async {
    answer = () async =>
        jsonAnswer(429, {'success': false, 'error': 'Too many requests'});
    final l = await open(tester);

    await type(tester, '123456');

    expect(find.text(l.twoStepTooMany), findsOneWidget);
  });

  testWidgets('a reset that no longer waits says so and can start anew',
      (tester) async {
    final l = await open(tester, methods: {
      'totp',
      'recovery_code',
      'email_reset'
    }, recovery: {
      'requestedAt': '2027-01-01T10:00:00Z',
      'availableAt': '2027-01-04T10:00:00Z',
      'expiresAt': '2027-01-11T10:00:00Z',
    });
    answer = () async => jsonAnswer(409, {
          'success': false,
          'errorCode': 'TWO_FACTOR_RECOVERY_NOT_READY',
          'availableAt': null,
        });
    await press(tester, l.twoStepChallengeNoPhone);
    await tester.pumpAndSettle();

    await press(tester, l.twoStepRecoveryCompleteAction);
    await tester.pumpAndSettle();

    expect(
        find.text('This reset is no longer waiting. You can start a new one.'),
        findsOneWidget);
    expect(find.text(l.twoStepRecoveryCompleteAction), findsNothing);
    expect(find.text(l.twoStepRecoveryStartAction), findsOneWidget);
  });

  testWidgets('the challenge is a secure screen while it stands',
      (tester) async {
    final secured = <bool>[];
    const channel = MethodChannel('art.kubus/secure_screen');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      secured.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final l = await open(tester);
    expect(secured, [true]);

    await tester.tap(find.byTooltip(l.commonBack));
    await tester.pumpAndSettle();
    expect(secured, [true, false]);
  });
}
