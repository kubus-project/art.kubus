import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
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
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/auth_methods_panel_sections.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/qa_font_loader.dart';

/// The review of 23 December, one behaviour each.
Widget _app(Widget home,
        {ValueChanged<RouteSettings>? onRoute,
        Locale locale = const Locale('en'),
        WalletProvider? wallet}) =>
    MultiProvider(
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
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: home,
        onGenerateRoute: (settings) {
          onRoute?.call(settings);
          return MaterialPageRoute<void>(builder: (_) => const Scaffold());
        },
      ),
    );

http.Response _json(Object body, [int status = 200, Map<String, String>? h]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json', ...?h});

void _serve(FutureOr<http.Response> Function(http.Request) answer) =>
    BackendApiService()
        .setHttpClient(MockClient((request) async => answer(request)));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _sendSignIn(WidgetTester tester, AppLocalizations words) async {
  await tester.ensureVisible(find.text(words.authContinueWithEmail));
  await tester.tap(find.text(words.authContinueWithEmail));
  await _settle(tester);
  await tester.enterText(
      find.byType(TextField).first, 'person@example.invalid');
  await tester.enterText(find.byType(TextField).last, 'Password123');
  tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
  await _settle(tester);
}

/// A connected wallet whose session takes as long as the test says.
class _HeldWallet extends WalletProvider {
  _HeldWallet() : super(deferInit: true);

  final held = Completer<void>();

  @override
  String? get currentWalletAddress => 'made-up-wallet';

  @override
  Future<bool> ensureBackendSessionForActiveSigner(
      {String? walletAddress, int? expectedAuthEpoch}) async {
    await held.future;
    return false;
  }
}

/// The page's Back, brought into view first so the tap cannot miss.
Future<void> _tapBack(WidgetTester tester) async {
  final back = find.byKey(const Key('page_back'), skipOffstage: false);
  await tester.ensureVisible(back);
  await tester.pump();
  await tester.tap(back);
}

class _StandsAside extends PostAuthCoordinator {
  const _StandsAside();

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async =>
      PostAuthResult.stoodAside;
}

class _Fails extends _StandsAside {
  const _Fails();

  @override
  Future<PostAuthResult> complete({
    required BuildContext context,
    required AuthOrigin origin,
    required Map<String, dynamic> payload,
    String? redirectRoute,
    Object? redirectArguments,
    String? walletAddress,
    Object? userId,
    bool embedded = false,
    bool modalReauth = false,
    bool requiresWalletBackup = false,
    bool requiresWalletSetup = false,
    bool registrationOpenedFromSignIn = false,
    ProtectedActionRequirements requirements =
        ProtectedActionRequirements.accountOnly,
    Future<void> Function()? onBeforeSavedItemsSync,
    required ValueChanged<PostAuthStage> onStageChanged,
  }) async =>
      PostAuthResult.failed;
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setAuthTokenForTesting(null);
  });

  late AppLocalizations l;
  setUpAll(() async {
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Future<void> openLink(WidgetTester tester, {String? email}) async {
    await tester.pumpWidget(
        _app(VerifyEmailScreen(email: email, token: 'from-the-mail')));
    await _settle(tester);
  }

  bool announced(WidgetTester tester) =>
      tester.widget<AuthEntryShell>(find.byType(AuthEntryShell)).announceLead;

  for (final failure in ['offline', 'a server error', 'a limit']) {
    testWidgets('$failure does not make the link dead', (tester) async {
      var calls = 0;
      _serve((request) {
        calls += 1;
        if (failure == 'offline') throw http.ClientException('offline');
        // No wait named, so the limit does not outlive this case.
        return failure == 'a limit'
            ? _json({'success': false}, 429, {'retry-after': '0'})
            : _json({'success': false}, 500);
      });
      await openLink(tester, email: 'person@example.invalid');

      expect(find.text(l.authVerifyLinkDeadLead), findsNothing);
      expect(find.text(l.authVerifyEmailFailedInline), findsOneWidget);
      expect(find.text(l.authVerifyLinkOpened), findsOneWidget);
      expect(find.text(l.authVerifyEmailStatusPending), findsNothing);
      final before = calls;
      await tester.ensureVisible(find.text(l.commonRetry));
      await tester.tap(find.text(l.commonRetry));
      await _settle(tester);
      expect(calls, greaterThan(before));
      expect(find.text(l.authVerifyEmailFailedInline), findsOneWidget);
    });
  }

  testWidgets('a dead link is said aloud', (tester) async {
    _serve((_) => _json({'success': false}, 410));
    await openLink(tester);
    expect(find.text(l.authVerifyLinkDeadLead), findsOneWidget);
    expect(announced(tester), isTrue);
  });

  testWidgets('a second opening by a verified person, known by the address',
      (tester) async {
    _serve((request) => request.url.path.endsWith('/email-status')
        ? _json({
            'success': true,
            'data': {'verified': true}
          })
        : _json({'success': false}, 400));
    await openLink(tester, email: 'person@example.invalid');

    expect(find.text(l.authVerifyLinkDeadLead), findsNothing);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
  });

  // Twelfth review, 1: an address found verified is not the account signed in.
  for (final own in [true, false]) {
    testWidgets(
        'a used link of ${own ? 'the signed-in' : 'another'} account '
        '${own ? 'goes on' : 'does not go on with the one signed in'}',
        (tester) async {
      BackendApiService().setAuthTokenForTesting(AccountSessionFixture.jwt(
          accountId: 'acc-1',
          email: own ? 'Person@example.invalid' : 'other@example.invalid'));
      addTearDown(AccountSessionFixture.end);
      _serve((request) => request.url.path.endsWith('/email-status')
          ? _json({
              'success': true,
              'data': {'verified': true}
            })
          : _json({'success': false}, 400));
      await openLink(tester, email: 'person@example.invalid');

      expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
      expect(find.text(l.authVerifyEmailOtherAccountBody),
          own ? findsNothing : findsOneWidget);
      expect(find.widgetWithText(KubusButton, l.commonSignIn),
          own ? findsNothing : findsOneWidget);
    });
  }

  // Second review, 9: the signed-in account says nothing about the link.
  testWidgets('a refused link is not called verified for the signed-in account',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('cached-token');
    _serve((request) => request.url.path.endsWith('/account-security-status')
        ? _json({
            'success': true,
            'data': {'hasEmail': true, 'emailVerified': true}
          })
        : _json({'success': false}, 400));
    await openLink(tester);

    expect(find.text(l.authVerifyLinkDeadLead), findsOneWidget);
    expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
  });

  // Second review, 5.
  testWidgets('a link of another account does not replace the session',
      (tester) async {
    BackendApiService()
        .setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'acc-1'));
    addTearDown(AccountSessionFixture.end);
    _serve((_) => _json({
          'success': true,
          'data': {
            'verified': true,
            'token': AccountSessionFixture.jwt(accountId: 'acc-2'),
            'user': {'id': 'acc-2', 'email': 'other@example.invalid'},
          },
        }));
    RouteSettings? pushed;
    await tester.pumpWidget(_app(
        const VerifyEmailScreen(token: 'from-the-mail'),
        onRoute: (settings) => pushed = settings));
    await _settle(tester);

    expect(BackendApiService().authAccountKey, 'acc-1');
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.authVerifyEmailOtherAccountBody), findsOneWidget);
    // It does not carry on by itself.
    await tester.pump(const Duration(seconds: 6));
    expect(pushed, isNull);
    await tester.tap(find.widgetWithText(KubusButton, l.commonSignIn));
    await _settle(tester);
    expect(pushed?.name, '/sign-in');
    expect((pushed?.arguments as Map?)?['email'], 'other@example.invalid');
    expect(BackendApiService().authAccountKey, 'acc-1');
  });

  // Eleventh review, 1: a credential that names nobody is not taken for the
  // account of the link.
  testWidgets('a link does not replace a session that names nobody',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('opaque-credential');
    addTearDown(AccountSessionFixture.end);
    _serve((_) => _json({
          'success': true,
          'data': {
            'verified': true,
            'token': AccountSessionFixture.jwt(accountId: 'acc-2'),
            'user': {'id': 'acc-2', 'email': 'other@example.invalid'},
          },
        }));
    await tester.pumpWidget(_app(const VerifyEmailScreen(token: 'mailed')));
    await _settle(tester);

    expect(BackendApiService().getAuthToken(), 'opaque-credential');
    expect(find.text(l.authVerifyEmailOtherAccountBody), findsOneWidget);
  });

  // Second review, 8.
  testWidgets('resend on the verify page never shows the server sentence',
      (tester) async {
    _serve(
        (_) => _json({'success': true, 'message': 'Server words in English.'}));
    await tester.pumpWidget(
        _app(const VerifyEmailScreen(email: 'person@example.invalid')));
    await _settle(tester);
    await tester.tap(find.text(l.authVerifyEmailResendButton));
    await _settle(tester);
    expect(find.text('Server words in English.'), findsNothing);
    expect(find.text(l.authVerifyEmailResendToast), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  // Second review, 1: the keyboard does not build the form anew.
  for (final width in [390.0, 1024.0]) {
    for (final page in ['sign-in', 'registration', 'verify', 'wallet']) {
      testWidgets('the keyboard keeps the $page form at ${width.round()}',
          (tester) async {
        if (page == 'wallet' &&
            !AppConfig.allowsDestination(AppDestination.wallet)) {
          return;
        }
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        _serve((_) => _json({'success': false}, 404));
        await tester.pumpWidget(_app(switch (page) {
          'registration' => const AuthMethodsPanel(),
          'verify' => const VerifyEmailScreen(email: 'a@example.invalid'),
          _ => const SignInScreen(),
        }));
        await _settle(tester);
        if (page == 'sign-in' || page == 'registration') {
          await tester.ensureVisible(find.text(l.authContinueWithEmail));
          await tester.tap(find.text(l.authContinueWithEmail));
          await _settle(tester);
        }
        if (page == 'wallet') {
          await tester.ensureVisible(find.text(l.authUseWalletInstead));
          await tester.pump();
          await tester.tap(find.text(l.authUseWalletInstead));
          await _settle(tester);
        }
        final State<StatefulWidget> before;
        if (page == 'wallet') {
          before = tester.state(find.byType(ConnectWallet));
        } else {
          final field = find.byType(EditableText).first;
          await tester.ensureVisible(field);
          await tester.tap(field);
          await tester.enterText(field, 'typed@example.invalid');
          await tester.pump();
          before = tester.state(field);
        }

        for (final inset in [320.0, 0.0]) {
          tester.view.viewInsets = FakeViewPadding(bottom: inset);
          await _settle(tester);
          if (page == 'wallet') {
            expect(tester.state(find.byType(ConnectWallet)), same(before));
          } else {
            final field = find.byType(EditableText).first;
            expect(tester.state(field), same(before), reason: 'at $inset');
            final text = tester.widget<EditableText>(field);
            expect(text.focusNode.hasFocus, isTrue, reason: 'at $inset');
            expect(text.controller.text, 'typed@example.invalid');
          }
          expect(tester.takeException(), isNull);
        }
        await tester.pump(const Duration(seconds: 20));
      });
    }
  }

  // Second review, 6.
  for (final method in ['email', 'Google']) {
    testWidgets('the ways out rest while the $method request is out',
        (tester) async {
      final held = Completer<void>();
      _serve((request) async {
        if (request.url.path.contains('/api/auth/login/')) await held.future;
        return _json({'success': false}, 401);
      });
      RouteSettings? pushed;
      await tester.pumpWidget(
          _app(const Scaffold(), onRoute: (settings) => pushed = settings));
      unawaited(Navigator.of(tester.element(find.byType(Scaffold)))
          .push(MaterialPageRoute<void>(builder: (_) => const SignInScreen())));
      await _settle(tester);
      final state = tester.state(find.byType(SignInScreen)) as dynamic;
      if (method == 'email') {
        await tester.tap(find.text(l.authContinueWithEmail));
        await _settle(tester);
        await tester.enterText(
            find.byType(TextField).first, 'person@example.invalid');
        await tester.enterText(find.byType(TextField).last, 'Password123');
        tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
      } else {
        unawaited(state.debugHandleWebGoogleAuthResult(GoogleAuthResult(
            idToken: 'made-up',
            email: 'person@example.invalid',
            displayName: 'Person')) as Future<void>);
      }
      await _settle(tester);

      TextButton link(String label) =>
          tester.widget<TextButton>(find.widgetWithText(TextButton, label));
      if (method == 'email') {
        expect(link(l.authForgotPasswordLink).onPressed, isNull);
      }
      expect(link(l.commonSkip).onPressed, isNull);
      expect(link(l.authNeedAccountRegister).onPressed, isNull);
      await tester.tap(find.byKey(const Key('page_back')));
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      if (method == 'email') expect(find.byType(TextField), findsWidgets);
      expect(pushed, isNull);

      held.complete();
      await _settle(tester);
      if (method == 'email') {
        expect(link(l.authForgotPasswordLink).onPressed, isNotNull);
      }
      expect(link(l.commonSkip).onPressed, isNotNull);
      expect(link(l.authNeedAccountRegister).onPressed, isNotNull);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      if (method == 'email') await tester.pump(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 20));
    });
  }

  testWidgets('an answer after the page has gone touches no context',
      (tester) async {
    await tester.pumpWidget(_app(const SignInScreen()));
    final state = tester.state(find.byType(SignInScreen)) as dynamic;
    await tester.pumpWidget(_app(const Scaffold()));
    await _settle(tester);
    await expectLater(
        state.debugTriggerAuthSuccess(const <String, dynamic>{})
            as Future<void>,
        completes);
  });

  testWidgets('Send again says so', (tester) async {
    var calls = 0;
    _serve((_) {
      calls += 1;
      return _json({'success': true});
    });
    await tester.pumpWidget(_app(
        const ForgotPasswordScreen(initialEmail: 'person@example.invalid')));
    await tester.tap(find.byType(KubusButton));
    await _settle(tester);
    expect(find.text(l.authSentAgain), findsNothing);

    await tester.tap(find.text(l.authSendAgain));
    await _settle(tester);
    expect(calls, 2);
    expect(find.text(l.authSentAgain), findsOneWidget);
    expect(tester.getSemantics(find.text(l.authSentAgain)),
        matchesSemantics(label: l.authSentAgain, isLiveRegion: true));
  });

  testWidgets('Send again waits as long as the server says', (tester) async {
    var calls = 0;
    _serve((_) {
      calls += 1;
      return calls == 1
          ? _json({'success': true})
          : _json({'success': false}, 429, {'retry-after': '120'});
    });
    await tester.pumpWidget(_app(
        const ForgotPasswordScreen(initialEmail: 'person@example.invalid')));
    await tester.tap(find.byType(KubusButton));
    await _settle(tester);
    await tester.tap(find.text(l.authSendAgain));
    await _settle(tester);

    TextButton again() => tester
        .widget<TextButton>(find.widgetWithText(TextButton, l.authSendAgain));
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    expect(find.text(l.authSentAgain), findsNothing);
    expect(find.text(l.authForgotPasswordFailedInline), findsNothing);
    expect(again().onPressed, isNull);

    await tester.pump(const Duration(seconds: 121));
    expect(again().onPressed, isNotNull);
    expect(find.text(l.authSendAgainInMinutes(2)), findsNothing);
  });

  testWidgets('an embedded run that stands aside can be left', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(
      body: PostAuthLoadingScreen(
        payload: {},
        origin: AuthOrigin.emailPassword,
        embedded: true,
        presentation: PostAuthLoadingPresentation.inline,
        coordinator: _StandsAside(),
      ),
    )));
    await _settle(tester);
    expect(find.text(l.postAuthRetry), findsOneWidget);
    expect(tester.widget<KubusButton>(find.byType(KubusButton)).onPressed,
        isNotNull);
  });

  testWidgets('a host takes its form back when the run stands aside',
      (tester) async {
    await tester.pumpWidget(_app(const Scaffold(
        body: SignInScreen(
            embedded: true, postAuthCoordinator: _StandsAside()))));
    final state = tester.state(find.byType(SignInScreen)) as dynamic;
    await state.debugTriggerAuthSuccess(const <String, dynamic>{});
    await _settle(tester);
    expect(find.byType(PostAuthLoadingScreen), findsNothing);
    expect(find.text(l.authContinueWithEmail), findsOneWidget);
  });

  testWidgets('registration makes one post-auth run', (tester) async {
    _serve((_) => _json({'success': false}, 404));
    await tester.pumpWidget(_app(const AuthMethodsPanel()));
    final state = tester.state(find.byType(AuthMethodsPanel)) as dynamic;
    // Not awaited: a pushed route answers only when it is popped.
    unawaited(state.debugTriggerAuthSuccess(const <String, dynamic>{},
        origin: AuthOrigin.google) as Future<void>);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(PostAuthLoadingScreen, skipOffstage: false),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 13));
    await tester.pump(const Duration(seconds: 13));
  });

  for (final page in ['sign-in', 'registration']) {
    testWidgets('Enter twice sends the $page form once', (tester) async {
      final held = Completer<void>();
      var calls = 0;
      _serve((request) async {
        if (request.url.path.endsWith('/api/auth/login/email') ||
            request.url.path.endsWith('/api/auth/register/email')) {
          calls += 1;
          await held.future;
        }
        return _json({'success': false}, 401);
      });
      await tester.pumpWidget(_app(
          page == 'sign-in' ? const SignInScreen() : const AuthMethodsPanel()));
      await _settle(tester);
      await tester.ensureVisible(find.text(l.authContinueWithEmail));
      await tester.tap(find.text(l.authContinueWithEmail));
      await _settle(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'person@example.invalid');
      await tester.enterText(fields.at(1), 'Password123');
      if (page == 'registration') {
        await tester.enterText(fields.at(2), 'Password123');
      }
      final last = tester.widgetList<TextField>(fields).last;
      last.onSubmitted!('');
      last.onSubmitted!('');
      await _settle(tester);
      expect(calls, 1);
      held.complete();
      await _settle(tester);
      await tester.pump(const Duration(seconds: 20));
    });
  }

  // R64: the pages with their own button theme show the same look.
  TextStyle drawn(WidgetTester tester, String label) => tester
      .widget<RichText>(find.descendant(
          of: find.widgetWithText(TextButton, label),
          matching: find.byType(RichText)))
      .text
      .style!;

  void expectAction(WidgetTester tester, String label, {bool off = false}) {
    final colors = KubusFamilyColors.of(
        tester.element(find.widgetWithText(TextButton, label)));
    final style = drawn(tester, label);
    expect(style.color, off ? colors.secondary : colors.active, reason: label);
    expect(
        style.decoration, off ? TextDecoration.none : TextDecoration.underline,
        reason: label);
  }

  testWidgets(
      'the text actions of sign-in are blue, underlined, quiet when off',
      (tester) async {
    final held = Completer<void>();
    _serve((request) async {
      if (request.url.path.contains('/api/auth/login/')) await held.future;
      return _json({'success': false}, 401);
    });
    await tester.pumpWidget(_app(const SignInScreen()));
    await _settle(tester);
    expectAction(tester, l.commonSkip);
    expectAction(tester, l.authNeedAccountRegister);
    await tester.tap(find.text(l.authContinueWithEmail));
    await _settle(tester);
    expectAction(tester, l.authForgotPasswordLink);
    await tester.enterText(
        find.byType(TextField).first, 'person@example.invalid');
    await tester.enterText(find.byType(TextField).last, 'Password123');
    tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
    await _settle(tester);
    expectAction(tester, l.commonSkip, off: true);
    held.complete();
    await _settle(tester);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('Back under a failed run is a text action', (tester) async {
    await tester.pumpWidget(_app(const PostAuthLoadingScreen(
      payload: {},
      origin: AuthOrigin.emailPassword,
      coordinator: _Fails(),
    )));
    await _settle(tester);
    expectAction(tester, l.commonBack);
  });

  // A host gives the embedded methods a fixed box; large text grows the
  // buttons past it, and every way in must stay reachable.
  for (final page in ['sign-in', 'registration']) {
    testWidgets('embedded $page methods scroll in a short box at 200 percent',
        (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_app(Scaffold(
        body: Column(children: [
          SizedBox(
            width: 278,
            height: 260,
            child: page == 'sign-in'
                ? const SignInScreen(embedded: true)
                : const AuthMethodsPanel(embedded: true),
          ),
        ]),
      )));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      final last = find.byType(KubusAuthMethodButton).last;
      await tester.ensureVisible(last);
      await tester.pump();
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(260));
      await tester.pump(const Duration(seconds: 20));
    });
  }

  for (final page in ['sign-in', 'registration']) {
    testWidgets('embedded $page methods start at the top of a tall box',
        (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: Column(children: [
          SizedBox(
            height: 560,
            child: page == 'sign-in'
                ? const SignInScreen(embedded: true)
                : const AuthMethodsPanel(embedded: true),
          ),
        ]),
      )));
      await _settle(tester);
      expect(tester.getRect(find.byType(KubusAuthMethodButton).first).top,
          lessThan(90));
      await tester.pump(const Duration(seconds: 20));
    });
  }

  testWidgets('a method button wraps at 320 and 200 percent', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sl = await AppLocalizations.delegate.load(const Locale('sl'));
    final label = sl.authContinueWithPasskey;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 800), textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              child: KubusAuthMethodButton(
                  onPressed: () {}, icon: Icons.key, label: label),
            ),
          ]),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    final button = tester.getRect(find.byType(KubusAuthMethodButton));
    final text = tester.getRect(find.text(label));
    expect(button.height, greaterThan(55));
    // Drawn at its own size, on more than one line, inside the button.
    expect(text.height, greaterThan(60));
    expect(text.right, lessThanOrEqualTo(button.right));
    expect(
        find.descendant(
            of: find.byType(KubusAuthMethodButton),
            matching: find.byType(FittedBox)),
        findsNothing);
  });

  // Third review, 1: one sentence for a wrong password, an unknown address and
  // an account without a password (lead's ruling of 23 December).
  for (final locale in const ['en', 'sl']) {
    for (final refusal in ['refused pair', 'no password']) {
      testWidgets('sign-in says one thing for a $refusal ($locale)',
          (tester) async {
        final words = await AppLocalizations.delegate.load(Locale(locale));
        final web3 = AppConfig.allowsDestination(AppDestination.wallet);
        final expected = locale == 'en'
            ? 'That email and password do not match. Try again, or reset the '
                'password. If you joined with Google'
                '${web3 ? ' or a wallet' : ''}, use that button instead.'
            : 'E-pošta in geslo se ne ujemata. Poskusi znova ali ponastavi '
                'geslo. Če imaš račun prek Googla'
                '${web3 ? ' ali denarnice' : ''}, uporabi tisti gumb.';
        _serve((request) => refusal == 'no password'
            ? _json({
                'success': false,
                'error': 'Password not set for this account',
                'errorCode': 'EMAIL_PASSWORD_NOT_CONFIGURED',
              }, 400)
            : _json({'success': false, 'error': 'Invalid credentials'}, 401));
        await tester
            .pumpWidget(_app(const SignInScreen(), locale: Locale(locale)));
        await _settle(tester);
        await _sendSignIn(tester, words);
        expect(find.text(expected), findsOneWidget);
        await tester.pump(const Duration(seconds: 20));
      });
    }
  }

  // Third review, 3: registration cannot be left with a request out.
  for (final method in ['email', 'Google', 'wallet']) {
    if (method == 'wallet' &&
        !AppConfig.allowsDestination(AppDestination.wallet)) {
      continue;
    }
    testWidgets('registration: the ways out rest while $method is out',
        (tester) async {
      final held = Completer<void>();
      _serve((request) async {
        if (request.url.path.contains('/api/auth/')) await held.future;
        return _json({'success': false}, 500);
      });
      await tester.pumpWidget(_app(const Scaffold()));
      unawaited(Navigator.of(tester.element(find.byType(Scaffold))).push(
          MaterialPageRoute<void>(builder: (_) => const AuthMethodsPanel())));
      await _settle(tester);
      Future<void>? out;
      if (method == 'email') {
        await tester.ensureVisible(find.text(l.authContinueWithEmail));
        await tester.tap(find.text(l.authContinueWithEmail));
        await _settle(tester);
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'person@example.invalid');
        await tester.enterText(fields.at(1), 'Password123');
        await tester.enterText(fields.at(2), 'Password123');
        tester.widgetList<TextField>(fields).last.onSubmitted!('');
      } else if (method == 'Google') {
        final sections = tester.widget<AuthMethodsPanelRegistrationMethods>(
            find.byType(AuthMethodsPanelRegistrationMethods));
        out = sections.onWebGoogleAuthResult(GoogleAuthResult(
            idToken: 'made-up',
            email: 'person@example.invalid',
            displayName: 'Person'));
        unawaited(out.catchError((Object _) {}));
      } else {
        await tester.ensureVisible(find.text(l.authUseWalletInstead));
        await tester.pump();
        await tester.tap(find.text(l.authUseWalletInstead));
        await _settle(tester);
        tester
            .widget<ConnectWallet>(find.byType(ConnectWallet))
            .onSigningInChanged!(true);
      }
      await _settle(tester);

      TextButton footer() => tester.widget<TextButton>(
          find.widgetWithText(TextButton, l.authHaveAccountSignIn));
      expect(footer().onPressed, isNull);
      await _tapBack(tester);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(AuthMethodsPanel), findsOneWidget);
      if (method == 'wallet') {
        expect(find.byType(ConnectWallet), findsOneWidget);
        tester
            .widget<ConnectWallet>(find.byType(ConnectWallet))
            .onSigningInChanged!(false);
      }
      held.complete();
      await _settle(tester);
      expect(footer().onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 20));
    });
  }

  if (AppConfig.allowsDestination(AppDestination.wallet)) {
    testWidgets('sign-in: the ways out rest while the wallet signs in',
        (tester) async {
      await tester.pumpWidget(_app(const SignInScreen()));
      await _settle(tester);
      await tester.ensureVisible(find.text(l.authUseWalletInstead));
      await tester.pump();
      await tester.tap(find.text(l.authUseWalletInstead));
      await _settle(tester);
      ConnectWallet wallet() =>
          tester.widget<ConnectWallet>(find.byType(ConnectWallet));
      wallet().onSigningInChanged!(true);
      await _settle(tester);
      expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, l.commonSkip))
              .onPressed,
          isNull);
      await _tapBack(tester);
      await _settle(tester);
      expect(find.byType(ConnectWallet), findsOneWidget);
      wallet().onSigningInChanged!(false);
      await _settle(tester);
      await _tapBack(tester);
      await _settle(tester);
      expect(find.byType(ConnectWallet), findsNothing);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('the wallet step says when its sign-in is out', (tester) async {
      final wallet = _HeldWallet();
      final said = <bool>[];
      await tester.pumpWidget(_app(
          Scaffold(
              body: ConnectWallet(
            embedded: true,
            authInline: true,
            onSigningInChanged: said.add,
            onFlowComplete: (_) {},
          )),
          wallet: wallet));
      await _settle(tester);
      (tester.state(find.byType(ConnectWallet)) as dynamic)
          .debugCloseConnectedWalletFlow();
      await _settle(tester);
      expect(said, [true]);
      expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, l.commonBack))
              .onPressed,
          isNull);
      wallet.held.complete();
      await _settle(tester);
      expect(said, [true, false]);
      await tester.pump(const Duration(seconds: 20));
    });
  }

  // Third review, 4: only a refused link is called invalid.
  for (final failure in [400, 410, 500, 429, 0]) {
    testWidgets('a reset that fails with $failure says what happened',
        (tester) async {
      _serve((_) {
        if (failure == 0) throw http.ClientException('offline');
        return _json({'success': false}, failure, {'retry-after': '0'});
      });
      await tester
          .pumpWidget(_app(const ResetPasswordScreen(token: 'from-the-mail')));
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, 'Password123');
      await tester.enterText(find.byType(TextField).last, 'Password123');
      await tester.ensureVisible(find.byType(KubusButton));
      await tester.pump();
      await tester.tap(find.byType(KubusButton));
      await _settle(tester);
      final dead = failure == 400 || failure == 410;
      expect(find.text(l.authResetPasswordFailedInline),
          dead ? findsOneWidget : findsNothing);
      // Fourth review, 11: a limited reset says how long to wait instead.
      expect(find.text(l.authSendAgainInMinutes(1)),
          failure == 429 ? findsOneWidget : findsNothing);
      expect(find.text('We could not reset your password just now. Try again.'),
          dead || failure == 429 ? findsNothing : findsOneWidget);
    });
  }

  // Third review, 5. Last: the client holds the limit for the whole run.
  testWidgets('a limited email sign-in says how long to wait', (tester) async {
    var calls = 0;
    _serve((_) {
      calls += 1;
      return _json({'success': false}, 429, {'retry-after': '120'});
    });
    await tester.pumpWidget(_app(const SignInScreen()));
    await _settle(tester);
    await _sendSignIn(tester, l);
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    // Held by the client: the second press sends nothing and says the same.
    tester.widget<TextField>(find.byType(TextField).last).onSubmitted!('');
    await _settle(tester);
    expect(calls, 1);
    expect(find.text(l.authSendAgainInMinutes(2)), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });
}
