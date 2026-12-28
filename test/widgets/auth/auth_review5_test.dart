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
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/passkey_error_mapper.dart';
import 'package:art_kubus/utils/kubus_failure.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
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

/// The lead's look at frames signin-8, one behaviour each.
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

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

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

  final web3 = AppConfig.allowsDestination(AppDestination.wallet);
  late AppLocalizations sl;
  setUpAll(() async {
    sl = await AppLocalizations.delegate.load(const Locale('sl'));
  });

  Finder problem(String text) =>
      find.widgetWithText(KubusProblemLine, text, skipOffstage: false);

  // 1: not confirmed yet is a state, not a failure.
  testWidgets('"not confirmed yet" is a plain sentence, said once',
      (tester) async {
    _serve((_) => _json({
          'success': true,
          'data': {'verified': false}
        }));
    await tester.pumpWidget(
        _app(const VerifyEmailScreen(email: 'person@example.invalid')));
    await _settle(tester);
    await _tap(tester, find.text(l.authVerifyLinkOpened));
    final sentence = find.text(l.authVerifyEmailNotConfirmedYet);
    expect(sentence, findsOneWidget);
    expect(find.byType(KubusProblemLine), findsNothing);
    expect(find.text(l.authVerifyEmailStatusPending), findsNothing);
    expect(
        find.ancestor(
            of: sentence,
            matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.liveRegion == true)),
        findsOneWidget);
    expect(tester.widget<Text>(sentence).style!.color,
        KubusFamilyColors.of(tester.element(sentence)).ink);
    final button =
        find.widgetWithText(KubusButton, l.authVerifyEmailResendButton);
    expect(tester.getRect(sentence).bottom,
        lessThanOrEqualTo(tester.getRect(button).top));
    expect(sl.authVerifyEmailNotConfirmedYet,
        'Še ni potrjeno. Odpri povezavo v sporočilu in poskusi znova.');
    await tester.pump(const Duration(seconds: 20));
  });

  // 2: the first mail has its own sentence.
  testWidgets('a mail that never left has its own sentence above the button',
      (tester) async {
    _serve((_) => _json({'success': false}, 500));
    await tester.pumpWidget(_app(const VerifyEmailScreen(
        email: 'person@example.invalid', mailNotSent: true)));
    await _settle(tester);
    expect(problem(l.authVerifyEmailNotSent), findsOneWidget);
    expect(find.text(l.authVerifyEmailResendFailedInline), findsNothing);
    expect(find.text(l.authVerifyEmailSentTo('person@example.invalid')),
        findsNothing);
    expect(find.text(l.authVerifyEmailSubtitle), findsNothing);
    final button =
        find.widgetWithText(KubusButton, l.authVerifyEmailResendButton);
    expect(tester.getRect(problem(l.authVerifyEmailNotSent)).bottom,
        lessThanOrEqualTo(tester.getRect(button).top));
    await _tap(tester, button);
    expect(problem(l.authVerifyEmailResendFailedInline), findsOneWidget);
    expect(find.text(l.authVerifyEmailNotSent), findsNothing);
    expect(l.authVerifyEmailNotSent, 'The mail was not sent. Try again.');
    expect(
        sl.authVerifyEmailNotSent, 'Sporočilo ni bilo poslano. Poskusi znova.');
    await tester.pump(const Duration(seconds: 20));
  });

  // 3: a method that fails says so above the methods.
  for (final page in ['sign-in', 'registration']) {
    Widget build() =>
        page == 'sign-in' ? const SignInScreen() : const AuthMethodsPanel();

    testWidgets('$page: a failed Google try stands above the methods',
        (tester) async {
      var held = Completer<GoogleAuthResult?>();
      GoogleAuthService().setSignInOverrideForTesting(() => held.future);
      await tester.pumpWidget(_app(build()));
      await _settle(tester);
      await _tap(tester, find.byType(GoogleSignInButton));
      held.completeError(Exception('made-up failure'));
      await _settle(tester);
      expect(problem(l.authGoogleSignInFailed), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.getRect(find.byType(KubusProblemLine)).bottom,
          lessThan(tester.getRect(find.byType(GoogleSignInButton)).top));
      // The next try takes it away, and calling it off says nothing.
      held = Completer<GoogleAuthResult?>();
      await _tap(tester, find.byType(GoogleSignInButton));
      expect(find.byType(KubusProblemLine), findsNothing);
      held.complete(null);
      await _settle(tester);
      expect(find.byType(KubusProblemLine), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 20));
    });

    if (web3) {
      testWidgets('$page: a failed wallet result stands above the methods',
          (tester) async {
        await tester.pumpWidget(_app(build()));
        await _settle(tester);
        final state = tester.state(find.byType(
            page == 'sign-in' ? SignInScreen : AuthMethodsPanel)) as dynamic;
        await state.debugHandleWalletFlowResult(
            const <String, dynamic>{'success': false, 'error': 'made-up'});
        await _settle(tester);
        expect(problem(l.authWalletSignInFailed), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        await _tap(tester, find.text(l.authContinueWithEmail));
        expect(find.byType(KubusProblemLine), findsNothing);
        await tester.pump(const Duration(seconds: 20));
      });
    }
  }

  test('a passkey prompt the person closed is not a failure', () {
    expect(signInPasskeyError(l, passkeyCancelledException()), isNull);
    expect(
        signInPasskeyError(l, mapWebAuthnException('NotAllowedError')), isNull);
    expect(signInPasskeyError(l, Exception('made-up')), isNotNull);
  });

  test('what counts as called off in a wallet', () {
    for (final error in <Object>[
      Exception('User rejected the request.'),
      Exception('WalletSignTransactionError: 4001'),
      StateError('Wallet sign-in was cancelled.'),
      StateError('External wallet disconnected.'),
    ]) {
      expect(isCalledOffByPerson(error), isTrue, reason: '$error');
    }
    for (final error in <Object>[
      TimeoutException('Wallet signature'),
      StateError('External wallet did not return a signature.'),
      Exception('HTTP 500'),
    ]) {
      expect(isCalledOffByPerson(error), isFalse, reason: '$error');
    }
  });

  if (web3) {
    Future<_SlowSigner> signing(WidgetTester tester) async {
      _serve((request) {
        if (request.url.path.endsWith('/challenge')) {
          return _json({
            'data': {'message': 'made-up challenge'}
          });
        }
        return _json({'success': false}, 404);
      });
      final wallet = _SlowSigner();
      await wallet.setReadOnlyWalletIdentity('made-up-wallet',
          persist: false, loadData: false);
      await tester.pumpWidget(_app(
          const Scaffold(body: ConnectWallet(embedded: true, authInline: true)),
          wallet: wallet));
      await _settle(tester);
      (tester.state(find.byType(ConnectWallet)) as dynamic)
          .debugCloseConnectedWalletFlow();
      await _settle(tester);
      return wallet;
    }

    testWidgets('a signature the person refused says nothing', (tester) async {
      final wallet = await signing(tester);
      wallet.signature.completeError(Exception('User rejected the request.'));
      await _settle(tester);
      expect(wallet.asked, 1);
      expect(find.byType(KubusProblemLine), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 100));
    });

    testWidgets('a signature that fails stands in the wallet step',
        (tester) async {
      final wallet = await signing(tester);
      wallet.signature.completeError(Exception('made-up failure'));
      await _settle(tester);
      expect(problem(l.authWalletSignInFailed), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 100));
    });

    testWidgets('a step chosen lower down opens at its own beginning',
        (tester) async {
      tester.view.physicalSize = const Size(390, 200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const Scaffold(
          body: ConnectWallet(embedded: true, authInline: true))));
      await _settle(tester);
      final step = find.byType(ConnectWallet);
      final options = find.descendant(
          of: step, matching: find.byType(KubusAuthMethodButton));
      await tester.ensureVisible(options.last);
      await tester.pump();
      expect(tester.getRect(find.text(l.connectWalletChooseTitle)).bottom,
          lessThan(0));
      await tester.tap(options.last);
      await _settle(tester);
      expect(tester.getRect(find.text(l.connectWalletSecureAccessTitle)).top,
          greaterThanOrEqualTo(0));
      expect(
          tester.getRect(find.text(l.commonBack)).top, greaterThanOrEqualTo(0));
    });

    // 4: the wallet step in the family's parts.
    for (final width in const [320.0, 390.0]) {
      testWidgets('the wallet step at ${width.round()}', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(const SignInScreen()));
        await _settle(tester);
        await _tap(tester, find.text(l.authUseWalletInstead));
        final step = find.byType(ConnectWallet);
        final buttons = find.descendant(
            of: step, matching: find.byType(KubusAuthMethodButton));
        expect(buttons, findsNWidgets(3));
        expect(find.descendant(of: step, matching: find.byType(KubusButton)),
            findsNothing);
        expect(find.text(l.connectWalletAdvancedBadge), findsNothing);
        final rects = [
          for (var i = 0; i < 3; i++) tester.getRect(buttons.at(i))
        ];
        for (var i = 0; i < 3; i++) {
          expect(rects[i].height, width == 320 ? greaterThanOrEqualTo(48) : 48);
        }
        expect(rects[1].top - rects[0].bottom, 13);
        expect(rects[2].top - rects[1].bottom, 13);
        double size(String text) =>
            tester.widget<Text>(find.text(text)).style!.fontSize!;
        expect(size(l.connectWalletChooseTitle), 17);
        expect(size(l.connectWalletChooseDescription), 15);
        for (final text in tester.widgetList<RichText>(
            find.descendant(of: step, matching: find.byType(RichText)))) {
          expect(text.text.style!.fontSize, greaterThanOrEqualTo(15),
              reason: text.text.toPlainText());
        }
        for (final (label, opens) in [
          (
            l.connectWalletOptionWalletConnectTitle,
            l.connectWalletWalletConnectDescription
          ),
          (l.connectWalletCreateTitle, l.connectWalletCreateDescription),
          (l.connectWalletLinkExistingTitle, l.connectWalletImportDescription),
        ]) {
          await _tap(tester, find.widgetWithText(KubusAuthMethodButton, label));
          expect(find.text(opens), findsOneWidget);
          await _tap(tester, find.byKey(const Key('page_back')));
        }
        await tester.pump(const Duration(seconds: 20));
      });
    }
  }
}
