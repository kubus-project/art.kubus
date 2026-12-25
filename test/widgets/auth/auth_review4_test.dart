import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/email_verification_success_screen.dart';
import 'package:art_kubus/screens/auth/forgot_password_screen.dart';
import 'package:art_kubus/screens/auth/reset_password_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/widgets/auth_wallet_entry_menu.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:art_kubus/widgets/google_sign_in_web_button_web.dart' as web;
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/qa_font_loader.dart';

/// The fourth review of the sign-in chapter, one behaviour each.
final _routes = <RouteSettings>[];

Widget _app(Widget home, {WalletProvider? wallet}) => MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => wallet ?? WalletProvider(deferInit: true)),
        ChangeNotifierProvider(create: (_) => CacheProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
      ],
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: home,
        onGenerateRoute: (settings) {
          _routes.add(settings);
          return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => Scaffold(body: Text('route ${settings.name}')));
        },
      ),
    );

/// A page below, so the page under test can be left.
Future<void> _over(WidgetTester tester, Widget page,
    {WalletProvider? wallet}) async {
  await tester
      .pumpWidget(_app(const Scaffold(body: Text('below')), wallet: wallet));
  unawaited(Navigator.of(tester.element(find.byType(Scaffold)))
      .push(MaterialPageRoute<void>(builder: (_) => page)));
  await _settle(tester);
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

/// What the server's sign-in limiter really answers: plain text.
http.Response _limited() => http.Response(
        'Too many authentication attempts. Please wait before retrying.', 429,
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'retry-after': '120',
        });

void _serve(FutureOr<http.Response> Function(http.Request) answer) =>
    BackendApiService()
        .setHttpClient(MockClient((request) async => answer(request)));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _openEmail(WidgetTester tester, AppLocalizations l) =>
    _tap(tester, find.text(l.authContinueWithEmail));

Future<void> _register(WidgetTester tester, AppLocalizations l) async {
  await _openEmail(tester, l);
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'person@example.invalid');
  await tester.enterText(fields.at(1), 'Password123');
  await tester.enterText(fields.at(2), 'Password123');
  tester.widgetList<TextField>(fields).last.onSubmitted!('');
  await _settle(tester);
}

Future<void> _signIn(WidgetTester tester, AppLocalizations l) async {
  await _openEmail(tester, l);
  await tester.enterText(
      find.byType(TextField).first, 'person@example.invalid');
  await tester.enterText(find.byType(TextField).last, 'Password123');
  tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
  await _settle(tester);
}

VoidCallback? _method(WidgetTester tester, String label) => tester
    .widget<KubusAuthMethodButton>(
        find.widgetWithText(KubusAuthMethodButton, label))
    .onPressed;

/// A wallet whose signature takes as long as the test says.
class _SlowSigner extends WalletProvider {
  _SlowSigner() : super(deferInit: true);

  final signature = Completer<String>();
  var asked = 0;

  @override
  bool get canTransact => true;

  @override
  Future<String> signMessage(String message) {
    asked += 1;
    return signature.future;
  }
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setAuthTokenForTesting(null);
    GoogleAuthService().setSignInOverrideForTesting(null);
    _routes.clear();
  });

  late AppLocalizations l;
  setUpAll(() async {
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });

  // 3: the wallet signature.
  if (AppConfig.allowsDestination(AppDestination.wallet)) {
    Future<({_SlowSigner wallet, List<String> paths, List<bool> said})> signing(
        WidgetTester tester, List<Object?> done) async {
      final paths = <String>[];
      _serve((request) {
        paths.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/challenge')) {
          return _json({
            'data': {'message': 'made-up challenge'}
          });
        }
        return _json({
          'success': true,
          'data': {
            'token': 'made-up-token',
            'user': {'walletAddress': 'made-up-wallet'}
          }
        }, request.url.path.endsWith('/auth/login') ? 200 : 404);
      });
      final wallet = _SlowSigner();
      await wallet.setReadOnlyWalletIdentity('made-up-wallet',
          persist: false, loadData: false);
      final said = <bool>[];
      await tester.pumpWidget(_app(
          Scaffold(
              body: ConnectWallet(
            embedded: true,
            authInline: true,
            onSigningInChanged: said.add,
            onFlowComplete: done.add,
          )),
          wallet: wallet));
      await _settle(tester);
      (tester.state(find.byType(ConnectWallet)) as dynamic)
          .debugCloseConnectedWalletFlow();
      await _settle(tester);
      expect(wallet.asked, 1);
      return (wallet: wallet, paths: paths, said: said);
    }

    testWidgets('an unanswered signature ends by itself after 90 seconds',
        (tester) async {
      final done = <Object?>[];
      final run = await signing(tester, done);
      await tester.pump(const Duration(seconds: 91));
      await _settle(tester);
      expect(run.said, [true, false]);
      expect(find.text(l.authWalletSignInFailed), findsOneWidget);
      expect(run.wallet.asked, 1, reason: 'it must not ask a second time');
      run.wallet.signature.complete('late');
      await _settle(tester);
      expect(run.paths.where((p) => p == 'POST /api/auth/login'), isEmpty);
      expect(done, isEmpty);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('Cancel discards a late signature', (tester) async {
      final done = <Object?>[];
      final run = await signing(tester, done);
      await _tap(tester, find.widgetWithText(TextButton, l.commonCancel));
      expect(run.said, [true, false]);
      run.wallet.signature.complete('late');
      await _settle(tester);
      expect(run.paths.where((p) => p == 'POST /api/auth/login'), isEmpty);
      expect(BackendApiService().getAuthToken() ?? '', isEmpty);
      expect(done, isEmpty);
      expect(find.text(l.authWalletSignInFailed), findsNothing);
      await tester.pump(const Duration(seconds: 100));
    });

    // 4: one Back.
    testWidgets('the wallet step has one Back and it goes up a step first',
        (tester) async {
      for (final page in <Widget>[
        const SignInScreen(),
        const AuthMethodsPanel()
      ]) {
        await tester.pumpWidget(const SizedBox());
        await _over(tester, page);
        await _tap(tester, find.text(l.authUseWalletInstead));
        expect(find.byKey(const Key('page_back')), findsOneWidget);
        expect(find.widgetWithText(TextButton, l.commonBack), findsNothing);
        for (final system in [false, true]) {
          await _tap(tester,
              find.text(AuthWalletEntryOption.createNewWallet.label(l)));
          expect(
              find.text(l.connectWalletCreateGenerateButton), findsOneWidget);
          if (system) {
            await tester.binding.handlePopRoute();
            await _settle(tester);
          } else {
            await _tap(tester, find.byKey(const Key('page_back')));
          }
          expect(find.byType(ConnectWallet), findsOneWidget);
          expect(find.text(l.connectWalletCreateGenerateButton), findsNothing);
        }
        await _tap(tester, find.byKey(const Key('page_back')));
        expect(find.byType(ConnectWallet), findsNothing);
        expect(find.text(l.authContinueWithEmail), findsOneWidget);
        await tester.pump(const Duration(seconds: 20));
      }
    });
  }

  // 5: no mail that was never sent.
  testWidgets('registration does not claim a mail the server did not send',
      (tester) async {
    _serve((_) => _json({
          'success': true,
          'data': {
            'emailVerificationSent': false,
            'requiresEmailVerification': true,
            'user': {'id': 'made-up'}
          }
        }, 201));
    await tester.pumpWidget(_app(const AuthMethodsPanel()));
    await _register(tester, l);
    expect(find.text(l.authVerifyEmailRegistrationToast), findsNothing);
    final verify = _routes.singleWhere((r) => r.name == '/verify-email');
    expect(verify.arguments,
        {'email': 'person@example.invalid', 'mailNotSent': true});
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('the verify page says that the mail did not leave',
      (tester) async {
    var sent = false;
    _serve((_) => _json({
          'success': true,
          'message': 'English server sentence',
          'data': {'emailVerificationSent': sent}
        }));
    await tester.pumpWidget(_app(const VerifyEmailScreen(
        email: 'person@example.invalid', mailNotSent: true)));
    await _settle(tester);
    expect(find.text(l.authVerifyEmailSentTo('person@example.invalid')),
        findsNothing);
    // The first mail has its own sentence (ruling after signin-8).
    expect(find.text(l.authVerifyEmailNotSent), findsOneWidget);
    await _tap(tester, find.text(l.authVerifyEmailResendButton));
    expect(find.text(l.authVerifyEmailResendToast), findsNothing);
    expect(find.byType(KubusProblemLine), findsOneWidget);
    sent = true;
    await _tap(tester, find.text(l.authVerifyEmailResendButton));
    expect(find.text(l.authVerifyEmailSentTo('person@example.invalid')),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  // 6: a signed-in person cannot fall back onto an auth page.
  for (final system in [false, true]) {
    testWidgets(
        '${system ? 'the system' : 'the page'} Back on the verified page carries on',
        (tester) async {
      _serve((_) => _json({'success': false}, 404));
      await _over(
          tester,
          const EmailVerificationSuccessScreen(
              autoContinue: true, sessionEstablished: true));
      if (system) {
        await tester.binding.handlePopRoute();
        await _settle(tester);
      } else {
        await _tap(tester, find.byKey(const Key('page_back')));
      }
      await tester.pump(const Duration(seconds: 8));
      await _settle(tester);
      expect(find.text('below'), findsNothing);
      expect(_routes, isNotEmpty, reason: 'it went on into the app');
      await tester.pump(const Duration(seconds: 40));
    });
  }

  // 7: the address travels.
  testWidgets('Continue after a link opened elsewhere keeps the address',
      (tester) async {
    await tester.pumpWidget(_app(
        const EmailVerificationSuccessScreen(email: 'person@example.invalid')));
    await _tap(tester, find.text(l.authVerifyEmailContinue));
    final signIn = _routes.singleWhere((r) => r.name == '/sign-in');
    expect(signIn.arguments, {'email': 'person@example.invalid'});
    await tester.pump(const Duration(seconds: 20));
  });

  // 8: Sign in on New account keeps where the person came from.
  testWidgets('New account goes back to the sign-in below it', (tester) async {
    await _over(tester, const AuthMethodsPanel(signInBelow: true));
    await _tap(tester, find.text(l.authHaveAccountSignIn));
    expect(find.text('below'), findsOneWidget);
    expect(_routes, isEmpty);
  });

  testWidgets('New account hands the redirect to sign-in', (tester) async {
    await tester.pumpWidget(_app(const AuthMethodsPanel(
        redirectRoute: '/a/made-up', redirectArguments: 7)));
    await _tap(tester, find.text(l.authHaveAccountSignIn));
    final signIn = _routes.singleWhere((r) => r.name == '/sign-in');
    expect(signIn.arguments,
        {'redirectRoute': '/a/made-up', 'redirectArguments': 7});
  });

  testWidgets('sign-in tells New account that it stands below it',
      (tester) async {
    await tester.pumpWidget(_app(const SignInScreen()));
    await _tap(tester, find.text(l.authNeedAccountRegister));
    final register = _routes.singleWhere((r) => r.name == '/register');
    expect((register.arguments! as Map)['signInBelow'], true);
  });

  testWidgets(
      'New account from sign-in carries its origin through auth success',
      (tester) async {
    await tester.pumpWidget(_app(const AuthMethodsPanel(signInBelow: true)));
    final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
    await state.debugTriggerAuthSuccess(const <String, dynamic>{
      'data': <String, dynamic>{'isNewUser': true},
    });
    await tester.pump();

    final loading = tester.widget<PostAuthLoadingScreen>(
      find.byType(PostAuthLoadingScreen),
    );
    expect(loading.registrationOpenedFromSignIn, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  });

  // 9: Sign in after a reset link.
  testWidgets('after a reset link, Sign in returns to the page below',
      (tester) async {
    _serve((_) => _json({'success': true}));
    await _over(tester,
        const ForgotPasswordScreen(initialEmail: 'person@example.invalid'));
    await _tap(tester, find.byType(KubusButton));
    await _tap(tester, find.text(l.commonSignIn));
    expect(find.text('below'), findsOneWidget);
    expect(_routes, isEmpty);
  });

  testWidgets('after a reset link, a first page takes the address to sign-in',
      (tester) async {
    _serve((_) => _json({'success': true}));
    await tester.pumpWidget(_app(
        const ForgotPasswordScreen(initialEmail: 'person@example.invalid')));
    await _tap(tester, find.byType(KubusButton));
    await _tap(tester, find.text(l.commonSignIn));
    final signIn = _routes.singleWhere((r) => r.name == '/sign-in');
    expect(signIn.arguments, {'email': 'person@example.invalid'});
  });

  // 10: one request at a time.
  for (final page in ['sign-in', 'registration']) {
    testWidgets('$page: the other methods rest while Google is out',
        (tester) async {
      final held = Completer<GoogleAuthResult?>();
      GoogleAuthService().setSignInOverrideForTesting(() => held.future);
      await tester.pumpWidget(_app(
          page == 'sign-in' ? const SignInScreen() : const AuthMethodsPanel()));
      await _settle(tester);
      await _tap(tester, find.byType(GoogleSignInButton));
      expect(_method(tester, l.authContinueWithEmail), isNull);
      if (AppConfig.allowsDestination(AppDestination.wallet)) {
        expect(_method(tester, l.authUseWalletInstead), isNull);
      }
      // The sheet is dismissed: the page is free again.
      held.complete(null);
      await _settle(tester);
      expect(_method(tester, l.authContinueWithEmail), isNotNull);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('$page: a Google sheet that never answers frees the page',
        (tester) async {
      GoogleAuthService().setSignInOverrideForTesting(
          () => Completer<GoogleAuthResult?>().future);
      await tester.pumpWidget(_app(
          page == 'sign-in' ? const SignInScreen() : const AuthMethodsPanel()));
      await _settle(tester);
      await _tap(tester, find.byType(GoogleSignInButton));
      await tester.pump(GoogleAuthService.interactiveLimit);
      await _settle(tester);
      expect(_method(tester, l.authContinueWithEmail), isNotNull);
      await tester.pump(const Duration(seconds: 20));
    });
  }

  testWidgets('the web Google window holds the page and ends by itself',
      (tester) async {
    final held = Completer<GoogleAuthResult?>();
    GoogleAuthService().setSignInOverrideForTesting(() => held.future);
    final busy = <bool>[];
    final results = <GoogleAuthResult>[];
    await tester.pumpWidget(_app(Scaffold(
      body: web.GoogleSignInWebButton(
        onAuthResult: (result) async => results.add(result),
        onBusyChanged: busy.add,
        isLoading: false,
        colorScheme: const ColorScheme.light(),
      ),
    )));
    await _tap(tester, find.byType(GoogleSignInButton));
    expect(busy, [true]);
    await tester.pump(GoogleAuthService.interactiveLimit);
    await _settle(tester);
    expect(busy, [true, false]);
    held.complete(GoogleAuthResult(
        idToken: 'late', email: 'a@example.invalid', displayName: null));
    await _settle(tester);
    expect(results, isEmpty);
  });

  // 12: the link being checked.
  testWidgets('the verify page holds its ways out while the link is checked',
      (tester) async {
    final held = Completer<void>();
    _serve((_) async {
      await held.future;
      return _json({'success': false}, 500);
    });
    await _over(tester, const VerifyEmailScreen(token: 'from-the-mail'));
    expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, l.commonSignIn))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const Key('page_back')));
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(_routes, isEmpty);
    held.complete();
    await _settle(tester);
    await _tap(tester, find.byKey(const Key('page_back')));
    expect(find.text('below'), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  // R68: the problem line, above the main button.
  testWidgets('a refused sign-in stands above the button, announced',
      (tester) async {
    _serve((_) => _json({'success': false}, 401));
    await tester.pumpWidget(_app(const SignInScreen()));
    await _settle(tester);
    await _signIn(tester, l);
    final line = find.byType(KubusProblemLine);
    final button = find.byType(KubusButton);
    expect(line, findsOneWidget);
    expect(tester.getRect(line).bottom,
        lessThanOrEqualTo(tester.getRect(button).top));
    expect(tester.getRect(line).left, tester.getRect(button).left);
    expect(
        find.descendant(
            of: line,
            matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.liveRegion == true)),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a failed registration stands above the button', (tester) async {
    _serve((_) => _json({'success': false}, 500));
    await tester.pumpWidget(_app(const AuthMethodsPanel()));
    await _register(tester, l);
    expect(find.widgetWithText(KubusProblemLine, l.authRegistrationFailed),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  // 1 and 11, last: the client holds each limit for the whole run.
  testWidgets('a limited sign-in says how long to wait, from plain text',
      (tester) async {
    var calls = 0;
    _serve((_) {
      calls += 1;
      return _limited();
    });
    await tester.pumpWidget(_app(const SignInScreen()));
    await _settle(tester);
    await _signIn(tester, l);
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
    await _settle(tester);
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a limited registration says how long to wait', (tester) async {
    var calls = 0;
    _serve((_) {
      calls += 1;
      return _limited();
    });
    await tester.pumpWidget(_app(const AuthMethodsPanel()));
    await _register(tester, l);
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    tester.widgetList<TextField>(find.byType(TextField)).last.onSubmitted!('');
    await _settle(tester);
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a limited password reset says how long to wait', (tester) async {
    var calls = 0;
    _serve((_) {
      calls += 1;
      return _limited();
    });
    await tester
        .pumpWidget(_app(const ResetPasswordScreen(token: 'from-the-mail')));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Password123');
    await tester.enterText(find.byType(TextField).last, 'Password123');
    await _tap(tester, find.byType(KubusButton));
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    await _tap(tester, find.byType(KubusButton));
    expect(calls, 1);
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a limited Google or passkey request reads plain text',
      (tester) async {
    _serve((_) => _limited());
    final api = BackendApiService();
    Object? google;
    Object? passkey;
    await tester.runAsync(() async {
      try {
        await api.loginWithGoogle(idToken: 'made-up');
      } catch (e) {
        google = e;
      }
      try {
        await api.getPasskeyLoginOptions();
      } catch (e) {
        passkey = e;
      }
    });
    expect(google, isNot(isA<FormatException>()));
    expect(passkey,
        isA<BackendApiRequestException>().having((e) => e.statusCode, '', 429));
  });
}
