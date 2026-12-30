import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/secure_account_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/two_factor_challenge_screen.dart';
import 'package:art_kubus/services/auth/two_factor_required.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/auth_session_coordinator.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock.dart';
import 'package:art_kubus/services/device_identity_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/security/recent_sign_in_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/two_factor_answers.dart';

/// A signer that can sign for [address].
class _Signer extends WalletProvider {
  _Signer(this.address) : super(deferInit: true);
  final String address;

  @override
  bool get canTransact => true;

  @override
  String? get currentWalletAddress => address;

  /// Set, the wallet keeps the message until it is completed.
  Completer<String>? silent;

  @override
  Future<String> signMessage(String message) =>
      silent?.future ?? Future.value('made-up-signature');
}

/// What the app is told when a session cannot go on.
class _Coordinator implements AuthSessionCoordinator {
  final failures = <AuthFailureContext>[];

  @override
  bool get isResolving => false;

  @override
  Future<AuthReauthResult> handleAuthFailure(AuthFailureContext context) async {
    failures.add(context);
    return const AuthReauthResult(AuthReauthOutcome.notEnabled);
  }

  @override
  Future<AuthReauthResult?> waitForResolution() async => null;

  @override
  void reset() {}
}

/// A browser-session bearer of the sample account.
String _browserBearer(String nonce, {required bool expired}) {
  final payload = <String, Object>{
    'id': 'sample',
    'sub': 'sample',
    'bsid': 'made-up-family',
    'nonce': nonce,
    'exp': expired ? 1000 : 2100000000,
  };
  final encoded =
      base64Url.encode(utf8.encode(jsonEncode(payload))).replaceAll('=', '');
  return 'e30.$encoded.';
}

/// The browser's cookie, which can still give a new bearer.
class _Cookie implements BrowserSessionApi {
  BrowserSessionOutcome? refusal;
  int restoreCalls = 0;
  int logoutCalls = 0;
  int issueCalls = 0;
  Completer<void>? issuing;

  /// Set, the answer waits until it is completed.
  Completer<void>? slow;
  String renewed = _browserBearer('renewed', expired: false);

  @override
  Future<BrowserSessionResult> restore() async {
    restoreCalls += 1;
    await slow?.future;
    if (refusal != null) {
      return BrowserSessionResult.failure(refusal!,
          statusCode: refusal == BrowserSessionOutcome.invalid ? 401 : null);
    }
    return BrowserSessionResult.success({
      'success': true,
      'data': {
        'token': renewed,
        'user': {'id': 'sample'},
      },
    });
  }

  @override
  Future<BrowserSessionResult> issue({required String loginToken}) async {
    issueCalls++;
    await issuing?.future;
    return BrowserSessionResult.success({
      'success': true,
      'data': {
        'token': _browserBearer('issued', expired: false),
        'user': {'id': 'sample'},
      },
    });
  }

  @override
  Future<BrowserSessionResult> logout() async {
    logoutCalls++;
    return BrowserSessionResult.success({'success': true});
  }
}

final _runOutBearer = 'e30.${base64Url.encode(utf8.encode(jsonEncode({
          'sub': 'sample',
          'exp': 1000,
        }))).replaceAll('=', '')}.';

final _challenge = TwoFactorRequiredException(
  pendingToken: 'made-up-pending',
  firstFactor: TwoFactorFirstFactor.email,
  expiresAt: DateTime(2100),
  methods: const {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Built on first use, inside a test: its HTTP client needs one.
  late final api = BackendApiService();
  late Map<String, http.Response Function()> answers;
  late AuthAttempt sheetAttempt;
  bool? result;
  final requests = <http.Request>[];
  Completer<http.Response>? held;
  late _Coordinator coordinator;
  _Signer? heldSigner;

  setUp(() {
    installEmptySecureStorage();
    SharedPreferences.setMockInitialValues({
      'secure_account_email': 'person@example.test',
      'secure_account_status_cache_v1': confirmationStatus(),
    });
    DeviceIdentityService.instance = DeviceIdentityService();
    result = null;
    answers = {};
    requests.clear();
    held = null;
    heldSigner = null;
    coordinator = _Coordinator();
    api
      ..resetCredentialStoreForTesting()
      ..bindAuthCoordinator(coordinator)
      ..setHttpClient(MockClient((request) async {
        requests.add(request);
        final answer = answers[request.url.path];
        if (answer == null) return jsonAnswer(404, {'success': false});
        if (held != null) return held!.future;
        return answer();
      }));
  });
  tearDown(() => api.setAuthTokenForTesting(null));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  http.Response session(String account) => jsonAnswer(200, {
        'success': true,
        'data': {
          'token': AccountSessionFixture.jwt(accountId: account),
          'user': {'id': account},
        },
      });

  Future<AppLocalizations> open(
    WidgetTester tester, {
    String? accountWallet,
    String? signer,
    bool offerWallet = true,
    bool realGate = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (!api.browserSessionBearerActive) {
      api.setAuthTokenForTesting(AccountSessionFixture.jwt(
          accountId: 'sample', wallet: accountWallet));
    }
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<ProfileProvider>(
            create: (_) => ProfileProvider()),
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => signer == null
                ? WalletProvider(deferInit: true)
                : (heldSigner = _Signer(signer))),
      ],
      child: MaterialApp(
        navigatorKey: realGate ? appNavigatorKey : null,
        routes: {
          '/sign-in': (_) => const Scaffold(body: Text('ordinary login'))
        },
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(children: [
              const TextField(key: ValueKey('typed_content')),
              TextButton(
                onPressed: () async => result = await showRecentSignInSheet(
                    context,
                    offerWallet: offerWallet),
                child: const Text('open'),
              ),
            ]),
          ),
        ),
      ),
    ));
    await tester.enterText(
        find.byKey(const ValueKey('typed_content')), 'half written');
    await tester.tap(find.text('open'));
    await settle(tester);
    sheetAttempt = tester
        .widget<RecentSignInSheet>(find.byType(RecentSignInSheet))
        .attempt;
    return AppLocalizations.of(tester.element(find.byType(RecentSignInSheet)))!;
  }

  for (final (name, accountWallet, offered) in [
    ('an account with no wallet', null, false),
    ('a wallet the account does not have', 'wallet-other', false),
    ('the wallet of the account', 'wallet-made-up', true),
  ]) {
    testWidgets('signing with the wallet: $name', (tester) async {
      final l = await open(tester,
          accountWallet: accountWallet, signer: 'wallet-made-up');

      // Never in a build without web3 (run with KUBUS_WEB3_ENABLED=false).
      final wallets = AppConfig.allowsDestination(AppDestination.wallet);
      expect(find.text(l.reauthSheetWalletAction),
          offered && wallets ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('another account is refused before anything is stored',
      (tester) async {
    answers['/api/auth/login/email'] = () => session('someone-else');
    final l = await open(tester);
    final before = api.getAuthToken();

    await confirmWithPassword(tester);

    expect(api.getAuthToken(), before);
    expect(find.text(l.reauthSheetWrongAccount), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('two-step: the code page, with a recovery code', (tester) async {
    answers['/api/auth/login/email'] = () => twoFactorChallenge();
    answers['/api/auth/two-factor/sign-in'] = () => session('sample');
    final l = await open(tester);

    await confirmWithPassword(tester);
    expect(find.byType(TwoFactorChallengeScreen), findsOneWidget);
    final recovery = find.text(l.twoStepChallengeUseRecoveryCode);
    await tester.ensureVisible(recovery);
    await tester.tap(recovery);
    await settle(tester);
    await tester.enterText(
        find.byKey(const ValueKey('two_step_recovery_field')), 'aaaaa-11111');
    await settle(tester);
    final next = find.text(l.commonContinue);
    await tester.ensureVisible(next);
    await tester.tap(next);
    await settle(tester);

    expect(result, isTrue);
  });

  testWidgets('two-step: a lock that runs out under a wrong account',
      (tester) async {
    answers['/api/auth/login/email'] = () => twoFactorChallenge();
    answers['/api/auth/two-factor/sign-in'] = () => jsonAnswer(429, {
          'errorCode': 'TWO_FACTOR_LOCKED',
          'retryAfterSeconds': 30,
          'recoveryCodeAllowed': true,
        });
    final l = await open(tester);
    await confirmWithPassword(tester);
    await tester.enterText(
        find.descendant(
            of: find.byType(TwoFactorChallengeScreen),
            matching: find.byType(TextField)),
        '123456');
    await settle(tester);
    expect(find.text(l.twoStepLockedUseRecoveryCode), findsOneWidget);

    answers['/api/auth/two-factor/sign-in'] = () => session('someone-else');
    final recovery = find.text(l.twoStepChallengeUseRecoveryCode);
    await tester.ensureVisible(recovery);
    await tester.tap(recovery);
    await settle(tester);
    await tester.enterText(
        find.byKey(const ValueKey('two_step_recovery_field')), 'aaaaa-11111');
    await settle(tester);
    final next = find.text(l.commonContinue);
    await tester.ensureVisible(next);
    await tester.tap(next);
    await settle(tester);
    expect(find.text(l.reauthSheetWrongAccount), findsOneWidget);

    // The lock of the first code ends while that sentence stands.
    await tester.pump(const Duration(seconds: 31));

    expect(tester.takeException(), isNull);
    expect(find.text(l.reauthSheetWrongAccount), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('the sign-in page from the sheet only confirms or cancels',
      (tester) async {
    final l = await open(tester);

    final other = find.text(l.reauthSheetOtherAction);
    await tester.ensureVisible(other);
    await tester.tap(other);
    await settle(tester);
    final page = find.byType(SignInScreen);
    expect(page, findsOneWidget);
    expect(find.text(l.commonSkip), findsNothing);
    expect(find.text(l.authNeedAccountRegister), findsNothing);

    await tester.tap(find.descendant(
        of: page, matching: find.byKey(const Key('page_back'))));
    await settle(tester);

    expect(page, findsNothing);
    expect(find.byType(RecentSignInSheet), findsOneWidget);
  });

  testWidgets('the sheet closes when the account changes', (tester) async {
    await open(tester);

    await api.clearAuth();
    await settle(tester);

    expect(find.byType(RecentSignInSheet), findsNothing);
    expect(result, isFalse);
  });

  String typedContent(WidgetTester tester) => tester
      .widget<EditableText>(find.descendant(
          of: find.byKey(const ValueKey('typed_content')),
          matching: find.byType(EditableText)))
      .controller
      .text;

  Future<void> toSignInPage(WidgetTester tester, AppLocalizations l) async {
    final other = find.text(l.reauthSheetOtherAction);
    await tester.ensureVisible(other);
    await tester.tap(other);
    await settle(tester);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await settle(tester);
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> signInWithEmailOnPage(
      WidgetTester tester, AppLocalizations l) async {
    final page = find.byType(SignInScreen);
    await press(
        tester,
        find.descendant(
            of: page, matching: find.text(l.authContinueWithEmail)));
    final fields = find.descendant(of: page, matching: find.byType(TextField));
    await tester.enterText(fields.at(0), 'person@example.test');
    await tester.enterText(fields.at(1), 'made-up-password');
    await press(tester,
        find.descendant(of: page, matching: find.text(l.authSignInWithEmail)));
  }

  final confirmations =
      <String, Future<void> Function(WidgetTester, AppLocalizations)>{
    'password': signInWithEmailOnPage,
    'Google': (tester, l) async {
      final dynamic page = tester.state(find.byType(SignInScreen));
      unawaited(page.debugHandleWebGoogleAuthResult(GoogleAuthResult(
          idToken: 'made-up-id-token',
          email: 'person@example.test',
          displayName: 'Person')) as Future<void>);
      await settle(tester);
    },
    'passkey': (tester, l) async {
      final dynamic page = tester.state(find.byType(SignInScreen));
      unawaited(page.debugPasskeyPrompt(
          Future.value(<String, dynamic>{'id': 'made-up'})) as Future<void>);
      await settle(tester);
    },
    'wallet': (tester, l) async {
      final dynamic page = tester.state(find.byType(SignInScreen));
      final owner =
          tester.widget<SignInScreen>(find.byType(SignInScreen)).confirmation!;
      final data = await owner.run(() => api.loginWithWallet(
          walletAddress: 'made-up', signature: 'sample', message: 'sample'));
      unawaited(page.debugTriggerAuthSuccess(data, origin: AuthOrigin.wallet)
          as Future<void>);
      await settle(tester);
    },
  };

  for (final MapEntry(key: way, value: confirm) in confirmations.entries) {
    testWidgets('the sign-in page confirms with $way and nothing else moves',
        (tester) async {
      answers['/api/auth/login/email'] = () => session('sample');
      answers['/api/auth/login/google'] = () => session('sample');
      answers['/api/auth/passkey/login/verify'] = () => session('sample');
      answers['/api/auth/login'] = () => session('sample');
      final l = await open(tester, offerWallet: false);
      await toSignInPage(tester, l);

      await confirm(tester, l);

      expect(find.byType(PostAuthLoadingScreen), findsNothing);
      expect(find.byType(SignInScreen), findsNothing);
      expect(find.byType(RecentSignInSheet), findsNothing);
      expect(result, isTrue);
      expect(typedContent(tester), 'half written');
    });
  }

  for (final google in [true, false]) {
    testWidgets(
        'ordinary prompt cannot cross a session change (Google $google)',
        (tester) async {
      await open(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      final context = tester.element(find.text('open'));
      unawaited(Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => const SignInScreen())));
      await settle(tester);
      final dynamic page = tester.state(find.byType(SignInScreen));
      final assertion = Completer<Map<String, dynamic>>();
      if (google) {
        page.googleWindowChanged(true);
      } else {
        unawaited(page.debugPasskeyPrompt(assertion.future) as Future<void>);
      }
      await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'B'));
      if (google) {
        await (page.debugHandleWebGoogleAuthResult(GoogleAuthResult(
            idToken: 'made-up',
            email: 'a@example.test',
            displayName: 'A')) as Future<void>);
      } else {
        assertion.complete({'id': 'sample'});
      }
      await settle(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(requests.where((r) => r.url.path.contains('/login/')), isEmpty);
      expect(api.authAccountKey, 'B');
    });
  }

  testWidgets('the wallet of the account confirms in the sheet',
      (tester) async {
    answers['/api/auth/challenge'] = () => jsonAnswer(200, {
          'success': true,
          'data': {
            'message': 'made-up message',
            'challenge': 'made-up message',
            'nonce': 'n',
            'expiresAt': '2027-01-01T00:00:00Z',
          },
        });
    answers['/api/auth/login'] = () => session('sample');
    final l = await open(tester,
        accountWallet: 'wallet-made-up', signer: 'wallet-made-up');

    await press(tester, find.text(l.reauthSheetWalletAction));

    expect(result, isTrue);
    expect(typedContent(tester), 'half written');
    final login = requests.lastWhere((r) => r.url.path == '/api/auth/login');
    expect(jsonDecode(login.body)['confirmAccountId'], 'sample');
  });

  testWidgets('a confirmation names the account and carries its bearer',
      (tester) async {
    answers['/api/auth/login/email'] = () => session('sample');
    await open(tester);
    final before = api.getAuthToken();

    await confirmWithPassword(tester);

    final login = requests.single;
    expect(jsonDecode(login.body)['confirmAccountId'], 'sample');
    expect(login.headers['Authorization'], 'Bearer $before');

    // Outside a confirmation a sign-in is what it always was.
    await api.loginWithEmail(
        email: 'person@example.test', password: 'made-up-password');
    expect(jsonDecode(requests.last.body),
        isNot(containsPair('confirmAccountId', anything)));
    expect(requests.last.headers.containsKey('Authorization'), isFalse);
  });

  http.Response mismatch() => jsonAnswer(
      409, {'success': false, 'errorCode': 'SIGN_IN_ACCOUNT_MISMATCH'});
  const different = 'That is a different account. '
      'Sign in with the one you are using now.';

  testWidgets('the server\'s refusal of another account is said in the sheet',
      (tester) async {
    answers['/api/auth/login/email'] = mismatch;
    await open(tester);

    await confirmWithPassword(tester);

    expect(find.text(different), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('and on the sign-in page', (tester) async {
    answers['/api/auth/login/email'] = mismatch;
    final l = await open(tester);
    await toSignInPage(tester, l);

    await signInWithEmailOnPage(tester, l);

    expect(find.text(different), findsOneWidget);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('an unverified address does not leave the confirming page',
      (tester) async {
    answers['/api/auth/login/email'] = () =>
        jsonAnswer(403, {'success': false, 'requiresEmailVerification': true});
    final l = await open(tester);
    await toSignInPage(tester, l);

    await signInWithEmailOnPage(tester, l);

    expect(tester.takeException(), isNull);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  for (final way in ['Cancel', 'a tap outside', 'Escape']) {
    testWidgets('closed by $way while signing in, the late answer is refused',
        (tester) async {
      answers['/api/auth/login/email'] = () => session('someone-else');
      final l = await open(tester);
      final before = api.getAuthToken();
      final late = held = Completer<http.Response>();

      await confirmWithPassword(tester);
      switch (way) {
        case 'Cancel':
          await press(tester, find.text(l.commonCancel));
        case 'a tap outside':
          await tester.tapAt(const Offset(5, 5));
          await settle(tester);
        default:
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await settle(tester);
      }
      held = null;
      late.complete(session('someone-else'));
      await settle(tester);

      expect(api.getAuthToken(), before);
      expect(sheetAttempt.current, isFalse);
      expect(sheetAttempt.hasProof, isFalse);
    });
  }

  testWidgets('an account without a password is told what to do',
      (tester) async {
    answers['/api/auth/login/email'] = () => jsonAnswer(400, {
          'success': false,
          'errorCode': 'EMAIL_PASSWORD_NOT_CONFIGURED',
        });
    await open(tester);

    await confirmWithPassword(tester);

    expect(
        find.text(
            'This account has no password. Choose “Sign in another way”.'),
        findsOneWidget);
  });

  testWidgets('a wrong password is said as such', (tester) async {
    answers['/api/auth/login/email'] = () =>
        jsonAnswer(401, {'success': false, 'error': 'Invalid credentials'});
    final l = await open(tester);

    await confirmWithPassword(tester);

    expect(find.text(l.twoStepWrongPassword), findsOneWidget);
  });

  Map<String, http.Response Function()> walletAnswers() => {
        '/api/auth/challenge': () => jsonAnswer(200, {
              'success': true,
              'data': {
                'message': 'made-up message',
                'challenge': 'made-up message',
                'nonce': 'n',
                'expiresAt': '2027-01-01T00:00:00Z',
              },
            }),
        '/api/auth/login': () => session('sample'),
      };

  Iterable<http.Request> sent(String path) =>
      requests.where((r) => r.url.path == path);

  /// The bearer runs out while the confirmation is open.
  void runOut() => api.setAuthTokenForTesting(_runOutBearer);

  _Cookie browser() {
    final cookie = _Cookie();
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    api.debugSetBrowserSessionForTesting(
        BrowserSessionController(
            api: cookie, lock: InProcessBrowserSessionLock()),
        isWeb: () => true);
    addTearDown(() {
      api.debugSetBrowserSessionForTesting(null);
      api.resetCredentialStoreForTesting();
    });
    return cookie;
  }

  for (final cache in [
    null,
    '{',
    '{}',
    '{"accountId":"other"}',
    '{"accountId":"sample","email":42}'
  ]) {
    testWidgets('no password for an unowned address ($cache)', (tester) async {
      SharedPreferences.setMockInitialValues({
        PreferenceKeys.secureAccountEmail: 'old@example.test',
        if (cache != null) PreferenceKeys.secureAccountStatusCacheV1: cache,
      });
      final l = await open(tester,
          accountWallet: 'wallet-made-up', signer: 'wallet-made-up');
      expect(find.byKey(const ValueKey('reauth_password')), findsNothing);
      // The wallet names its own account; it needs no address.
      expect(find.text(l.reauthSheetWalletAction), findsOneWidget);
      expect(find.text(l.reauthSheetOtherAction), findsOneWidget);
      expect(find.text(l.commonCancel), findsOneWidget);
    });
  }

  for (final way in ['password', 'other']) {
    for (final refusal in [
      null,
      BrowserSessionOutcome.rateLimited,
      BrowserSessionOutcome.unavailable,
    ]) {
      testWidgets('failed renewal explains recovery ($way, $refusal)',
          (tester) async {
        final cookie = browser()..refusal = refusal;
        if (refusal == null) cookie.slow = Completer<void>();
        api.debugSetBrowserSessionWaitsForTesting(
            restore: const Duration(milliseconds: 300));
        final l = await open(tester);
        api.setAuthTokenForTesting(_browserBearer('old', expired: true));
        if (way == 'password') {
          await confirmWithPassword(tester);
        } else {
          await press(tester, find.text(l.reauthSheetOtherAction));
        }
        expect(cookie.restoreCalls, 1);
        expect(find.text(l.browserSessionRestoreUnavailable), findsOneWidget);
        expect(find.text(l.reauthSheetOtherAction), findsOneWidget);
        expect(coordinator.failures, isEmpty);
        await press(tester, find.text(l.reauthSheetOtherAction));
        expect(coordinator.failures, hasLength(1));
        expect(cookie.restoreCalls, 1);
        cookie.slow?.complete();
        await settle(tester);
        expect(api.getAuthToken(), isNull);
      });
    }
  }

  testWidgets('a bound 401 explains expiry at ordinary sign-in',
      (tester) async {
    final cookie = browser()..renewed = _browserBearer('bound', expired: true);
    final gate = SecurityGateProvider();
    api.bindAuthCoordinator(gate);
    addTearDown(() {
      api.bindAuthCoordinator(coordinator);
      gate.dispose();
    });
    api.setAuthTokenForTesting(null);
    expect(await api.restoreBrowserSessionForStart(), isTrue);
    final l = await open(tester, realGate: true);
    expect(api.browserSessionBearerActive, isTrue);
    cookie.refusal = BrowserSessionOutcome.invalid;
    await press(tester, find.text(l.reauthSheetOtherAction));
    expect(cookie.restoreCalls, 2);
    expect(find.text('ordinary login'), findsOneWidget);
    expect(find.text(l.authReauthDialogMessage), findsOneWidget);
  });

  for (final leave in ['stay', 'cancel', 'switch']) {
    testWidgets('bound browser 401 during confirmation, $leave',
        (tester) async {
      final cookie = browser()
        ..renewed = _browserBearer('bound', expired: true);
      api.setAuthTokenForTesting(null);
      expect(await api.restoreBrowserSessionForStart(), isTrue);
      expect(api.browserSessionBearerActive, isTrue);
      final l = await open(tester);
      final answer = cookie.slow = Completer<void>();
      cookie.refusal = BrowserSessionOutcome.invalid;
      await press(tester, find.text(l.reauthSheetOtherAction));
      expect(cookie.restoreCalls, 2);
      if (leave == 'cancel') await press(tester, find.text(l.commonCancel));
      if (leave == 'switch') {
        await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'other'));
      }
      answer.complete();
      await settle(tester);
      expect(find.byType(RecentSignInSheet), findsNothing);
      expect(coordinator.failures.map((f) => f.path),
          leave == 'stay' ? ['/session/confirmation'] : <String>[]);
      expect(api.authAccountKey, leave == 'switch' ? 'other' : '');
    });
  }

  testWidgets('renewal refused while typing returns to the sheet',
      (tester) async {
    final cookie = browser()..refusal = BrowserSessionOutcome.unavailable;
    final l = await open(tester);
    await toSignInPage(tester, l);
    api.setAuthTokenForTesting(_browserBearer('old', expired: true));
    await signInWithEmailOnPage(tester, l);
    expect(cookie.restoreCalls, 1);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text(l.browserSessionRestoreUnavailable), findsOneWidget);
    await press(tester, find.text(l.commonCancel));
    expect(coordinator.failures, isEmpty);
  });

  testWidgets('Secure Account finishes loading across a browser renewal',
      (tester) async {
    final cookie = browser();
    final l = await open(tester);
    await press(tester, find.text(l.commonCancel));
    api.setAuthTokenForTesting(_browserBearer('old', expired: true));
    answers['/api/auth/account-security-status'] = () => jsonAnswer(200, {
          'data': {'hasEmail': true, 'email': 'renewed@example.test'}
        });
    final context = tester.element(find.text('open'));
    unawaited(Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const SecureAccountScreen())));
    await settle(tester);
    expect(cookie.restoreCalls, 1);
    expect(find.text('renewed@example.test'), findsOneWidget);
    expect(find.text(l.authSecureAccountAddPasswordButton), findsOneWidget);
  });

  void expectSignedOutPath(WidgetTester tester) {
    expect(find.byType(RecentSignInSheet), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text(different), findsNothing);
    expect(result, isFalse);
    expect(typedContent(tester), 'half written');
    expect(sheetAttempt.current, isFalse);
    expect(sheetAttempt.hasProof, isFalse);
    // The ordinary path of an ended session: not an /auth/ one, which the app
    // leaves to the screen that asked.
    expect(coordinator.failures, hasLength(1));
    expect(coordinator.failures.single.path, isNot(contains('/auth/')));
  }

  for (final way in ['password', 'wallet', 'the sign-in page']) {
    testWidgets('a session that ran out is signed out, asked with $way',
        (tester) async {
      answers.addAll(walletAnswers());
      answers['/api/auth/login/email'] = () => session('sample');
      final l = await open(tester,
          accountWallet: 'wallet-made-up', signer: 'wallet-made-up');
      runOut();

      switch (way) {
        case 'password':
          await confirmWithPassword(tester);
        case 'wallet':
          await press(tester, find.text(l.reauthSheetWalletAction));
        default:
          await press(tester, find.text(l.reauthSheetOtherAction));
      }

      expect(sent('/api/auth/login/email'), isEmpty);
      expect(sent('/api/auth/login'), isEmpty);
      expectSignedOutPath(tester);
    });
  }

  testWidgets('and when it runs out on the sign-in page', (tester) async {
    answers['/api/auth/login/email'] = () => session('sample');
    final l = await open(tester, offerWallet: false);
    await toSignInPage(tester, l);
    runOut();

    await signInWithEmailOnPage(tester, l);

    expect(sent('/api/auth/login/email'), isEmpty);
    expectSignedOutPath(tester);
  });

  for (final onPage in [false, true]) {
    final where = onPage ? 'sign-in page' : 'sheet';
    testWidgets('the server\'s word that it ended signs out from the $where',
        (tester) async {
      answers['/api/auth/login/email'] = () => jsonAnswer(
          401, {'success': false, 'errorCode': 'SIGN_IN_CONFIRMATION_EXPIRED'});
      final l = await open(tester, offerWallet: false);
      if (onPage) {
        await toSignInPage(tester, l);
        await signInWithEmailOnPage(tester, l);
      } else {
        await confirmWithPassword(tester);
      }

      expect(sent('/api/auth/login/email'), hasLength(1));
      expectSignedOutPath(tester);
    });
  }

  for (final way in ['password', 'wallet', 'the sign-in page']) {
    testWidgets('a browser renews the bearer first, asked with $way',
        (tester) async {
      answers.addAll(walletAnswers());
      answers['/api/auth/login/email'] = () => session('sample');
      final cookie = browser();
      final l = await open(tester,
          accountWallet: 'wallet-made-up', signer: 'wallet-made-up');
      api.setAuthTokenForTesting(_browserBearer('old', expired: true));

      switch (way) {
        case 'password':
          await confirmWithPassword(tester);
        case 'wallet':
          await press(tester, find.text(l.reauthSheetWalletAction));
        default:
          await press(tester, find.text(l.reauthSheetOtherAction));
          expect(cookie.restoreCalls, 1, reason: 'before the page opens');
          // The page stays open longer than a bearer lives.
          api.setAuthTokenForTesting(_browserBearer('later', expired: true));
          await signInWithEmailOnPage(tester, l);
      }

      final path =
          way == 'wallet' ? '/api/auth/login' : '/api/auth/login/email';
      expect(sent(path).single.headers['Authorization'],
          'Bearer ${cookie.renewed}');
      expect(result, isTrue);
      expect(coordinator.failures, isEmpty);
    });
  }

  final firstSteps = <String, Future<Object?> Function()>{
    '/api/auth/login/email': () => api.loginWithEmail(
        email: 'person@example.test', password: 'made-up-password'),
    '/api/auth/login/google': () => api.loginWithGoogle(idToken: 'made-up'),
    '/api/auth/login/google/code': () => api.loginWithGoogle(code: 'made-up'),
    '/api/auth/passkey/login/verify': () =>
        api.verifyPasskeyLogin(responsePayload: const {'id': 'made-up'}),
    '/api/auth/login': () => api.loginWithWallet(
        walletAddress: 'wallet-made-up',
        signature: 'made-up-signature',
        message: 'made-up message',
        expectedEpoch: api.authSessionEpoch),
    '/api/auth/register': () =>
        api.registerWallet(walletAddress: 'wallet-made-up'),
    '/api/auth/register/email': () => api.registerWithEmail(
        email: 'person@example.test', password: 'made-up-password'),
    '/api/auth/two-factor/sign-in': () =>
        api.completeTwoFactorSignIn(challenge: _challenge, code: '000000'),
  };

  for (final MapEntry(key: path, value: step) in firstSteps.entries) {
    test('$path is sent with a renewed bearer, or not at all', () async {
      answers[path] = () => session('sample');
      api.setAuthTokenForTesting(_runOutBearer);
      await expectLater(AuthAttempt().confirm(step), throwsA(anything));
      expect(sent(path), isEmpty);
      expect(coordinator.failures, hasLength(1));
      // The expired session is put away before the next one starts.
      await pumpEventQueue();

      final cookie = browser();
      api.setAuthTokenForTesting(_browserBearer('old', expired: true));
      final owner = AuthAttempt();
      addTearDown(owner.cancel);
      try {
        await owner.confirm(step);
      } catch (_) {
        // Only what left is looked at.
      }
      expect(sent(path).single.headers['Authorization'],
          'Bearer ${cookie.renewed}');
    });
  }

  for (final closed in [false, true]) {
    final what = closed ? 'closing' : 'a second tap';
    testWidgets('$what while the bearer is renewed opens no other page',
        (tester) async {
      final cookie = browser();
      final l = await open(tester, offerWallet: false);
      api.setAuthTokenForTesting(_browserBearer('old', expired: true));
      final slow = cookie.slow = Completer<void>();
      final other = find.text(l.reauthSheetOtherAction);
      await tester.ensureVisible(other);
      await settle(tester);
      await tester.tap(other);
      await tester.pump();
      if (closed) {
        await tester.tap(find.text(l.commonCancel));
        await tester.pump();
      } else {
        await tester.tap(other);
        await tester.pump();
      }

      slow.complete();
      await settle(tester);

      expect(find.byType(SignInScreen, skipOffstage: false),
          closed ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('closed while the wallet is silent, nothing is left behind',
      (tester) async {
    answers.addAll(walletAnswers());
    answers['/api/auth/login/email'] = () => session('someone-else');
    final l = await open(tester,
        accountWallet: 'wallet-made-up', signer: 'wallet-made-up');
    final signature = heldSigner!.silent = Completer<String>();
    await press(tester, find.text(l.reauthSheetWalletAction));

    await press(tester, find.text(l.commonCancel));
    expect(sheetAttempt.current, isFalse);
    expect(sheetAttempt.hasProof, isFalse);
    await api.clearAuth();
    await api.loginWithEmail(
        email: 'other@example.test', password: 'made-up-password');
    final after = api.getAuthToken();
    signature.complete('made-up-signature');
    await settle(tester);

    expect(sent('/api/auth/login'), isEmpty);
    expect(api.getAuthToken(), after);
    expect(after, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  // Closing or signing out takes the confirmation away. A step that began as
  // one and has not left yet must then not leave as an ordinary sign-in.
  for (final MapEntry(key: path, value: step) in firstSteps.entries) {
    test('$path is not sent once its confirmation is gone', () async {
      answers[path] = () => session('someone-else');
      api.setAuthTokenForTesting(
          AccountSessionFixture.jwt(accountId: 'sample'));
      final owner = AuthAttempt();
      final running = owner.confirm(step);
      owner.cancel();

      await expectLater(running, throwsA(isA<ConfirmationExpiredException>()));
      expect(sent(path), isEmpty);
    });
  }

  testWidgets('left while the bearer is renewed, nothing is sent afterwards',
      (tester) async {
    answers['/api/auth/login/email'] = () => session('someone-else');
    final cookie = browser();
    final l = await open(tester, offerWallet: false);
    await toSignInPage(tester, l);
    api.setAuthTokenForTesting(_browserBearer('old', expired: true));
    final slow = cookie.slow = Completer<void>();

    await signInWithEmailOnPage(tester, l);
    await press(
        tester,
        find.descendant(
            of: find.byType(SignInScreen),
            matching: find.byKey(const Key('page_back'))));
    await press(tester, find.text(l.commonCancel));
    slow.complete();
    await settle(tester);

    expect(sent('/api/auth/login/email'), isEmpty);
    expect(result, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('after a refused signature a sign-in on its way keeps the guard',
      (tester) async {
    answers.addAll(walletAnswers());
    answers['/api/auth/login/email'] = () => session('someone-else');
    final l = await open(tester,
        accountWallet: 'wallet-made-up', signer: 'wallet-made-up');
    final signature = heldSigner!.silent = Completer<String>();
    await press(tester, find.text(l.reauthSheetWalletAction));
    signature.completeError(Exception('made-up refusal'));
    await settle(tester);
    expect(find.text(l.reauthSheetFailed), findsOneWidget);

    final late = held = Completer<http.Response>();
    await confirmWithPassword(tester);
    await press(tester, find.text(l.commonCancel));
    expect(sheetAttempt.current, isFalse);
    expect(sheetAttempt.hasProof, isFalse);

    held = null;
    late.complete(session('someone-else'));
    await settle(tester);
    expect(sheetAttempt.current, isFalse);
    expect(sheetAttempt.hasProof, isFalse);
  });

  for (final google in [false, true]) {
    testWidgets(
        'a switch removes the populated confirmation page (Google $google)',
        (tester) async {
      final l = await open(tester);
      await toSignInPage(tester, l);
      final page = find.byType(SignInScreen);
      final dynamic state = tester.state(page);
      await press(tester, find.text(l.authContinueWithEmail));
      final fields =
          find.descendant(of: page, matching: find.byType(TextField));
      await tester.enterText(fields.at(1), 'made-up-private');
      await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'B'));
      if (google) {
        await (state.debugHandleWebGoogleAuthResult(GoogleAuthResult(
            idToken: 'made-up',
            email: 'a@example.test',
            displayName: 'Sample')) as Future<void>);
      }
      await settle(tester);
      expect(sent('/api/auth/login/google'), isEmpty);
      expect(page, findsNothing);
      expect(find.byType(RecentSignInSheet), findsNothing);
      expect(api.authAccountKey, 'B');
      expect(result, isFalse);
    });
  }

  for (final replaced in [false, true]) {
    testWidgets('cancel drops late same-account proof (new login $replaced)',
        (tester) async {
      final cookie = browser();
      final l = await open(tester);
      answers['/api/auth/login/email'] = () => session('sample');
      final late = held = Completer<http.Response>();
      await confirmWithPassword(tester);
      await press(tester, find.text(l.commonCancel));
      if (replaced) {
        await api.setAuthToken(AccountSessionFixture.jwt(accountId: 'B'));
      }
      final epoch = api.authSessionEpoch;
      held = null;
      late.complete(session('sample'));
      await settle(tester);
      expect(api.authSessionEpoch, epoch);
      expect(cookie.logoutCalls, 0);
      expect(cookie.issueCalls, 0);
      expect(result, isFalse);
    });
  }

  testWidgets('two-step proof never touches another tab’s cookie',
      (tester) async {
    final cookie = browser();
    await open(tester);
    final before = api.getAuthToken();
    final epoch = api.authSessionEpoch;
    answers['/api/auth/login/email'] = () => twoFactorChallenge();
    answers['/api/auth/two-factor/sign-in'] = () => session('sample');
    await confirmWithPassword(tester);
    await tester.enterText(
        find.descendant(
            of: find.byType(TwoFactorChallengeScreen),
            matching: find.byType(TextField)),
        '123456');
    await settle(tester);
    expect(result, isTrue);
    expect(api.authSessionEpoch, epoch);
    expect(api.getAuthToken(), before);
    expect(api.browserSessionBearerActive, isFalse);
    expect(cookie.logoutCalls, 0);
    expect(cookie.issueCalls, 0);
  });

  testWidgets('confirmation renews an expired family without issuing a cookie',
      (tester) async {
    final cookie = browser();
    final pending = cookie.issuing = Completer<void>();
    await open(tester);
    api.setAuthTokenForTesting(_browserBearer('old', expired: true));
    api.debugSetBrowserSessionWaitsForTesting(
        operation: const Duration(seconds: 1));
    answers['/api/auth/login/email'] = () => session('sample');
    await confirmWithPassword(tester);
    pending.complete();
    await settle(tester);
    expect(cookie.issueCalls, 0);
    expect(cookie.logoutCalls, 0);
    expect(api.getAuthToken(), cookie.renewed);
    expect(api.browserSessionBearerActive, isTrue);
    expect(result, isTrue);
  });

  for (final code in ['SIGN_IN_CONFIRMATION_EXPIRED', 'AUTH_REQUIRED']) {
    testWidgets(
        'real gate offers ordinary login for $code despite future expiry',
        (tester) async {
      final gate = SecurityGateProvider();
      api.bindAuthCoordinator(gate);
      addTearDown(() {
        api.bindAuthCoordinator(coordinator);
        gate.dispose();
      });
      answers['/api/auth/login/email'] =
          () => jsonAnswer(401, {'errorCode': code});
      await open(tester, realGate: true);
      await confirmWithPassword(tester);
      expect(api.getAuthToken(), isNull);
      expect(find.text('ordinary login'), findsOneWidget);
    });
  }

  testWidgets('a short password never leaves the sheet or enters diagnostics',
      (tester) async {
    await open(tester);
    const secret = 'xT7fake';
    final lines = <String>[];
    final saved = debugPrint;
    debugPrint =
        (String? message, {int? wrapWidth}) => lines.add(message ?? '');
    try {
      answers['/api/auth/login/email'] = () => jsonAnswer(400, {
            'errors': [
              {'value': secret}
            ],
          });
      await tester.enterText(
          find.byKey(const ValueKey('reauth_password')), secret);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      final count = sent('/api/auth/login/email').length;
      await expectLater(
          api.loginWithEmail(email: 'a@example.test', password: secret),
          throwsA(predicate<Object>((e) => !e.toString().contains(secret))));
      expect(lines.join(), isNot(contains(secret)));
      expect(sent('/api/diagnostics/error').any((r) => r.body.contains(secret)),
          isFalse);
      expect(count, 0);
    } finally {
      debugPrint = saved;
    }
  });

  // Last: the limit stays with the service.
  testWidgets('too many tries are said as such', (tester) async {
    answers['/api/auth/login/email'] =
        () => jsonAnswer(429, {'success': false});
    final l = await open(tester);

    await confirmWithPassword(tester);

    expect(find.text(l.twoStepTooMany), findsOneWidget);
  });
}
