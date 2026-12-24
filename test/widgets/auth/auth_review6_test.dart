import 'dart:async';
import 'dart:convert';
import 'dart:ui' show BoxHeightStyle;

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/reset_password_screen.dart';
import 'package:art_kubus/screens/auth/secure_account_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/external_wallet_chain_state.dart';
import 'package:art_kubus/services/external_wallet_modal_connector.dart';
import 'package:art_kubus/services/external_wallet_signer_service.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/qa_font_loader.dart';

/// The fifth review of the sign-in chapter, one behaviour each.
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

/// A wallet chooser that stays open for as long as the test says.
class _OpenModal extends ChangeNotifier
    implements ExternalWalletModalConnector {
  final opened = <Completer<void>>[];
  var connected = false;

  @override
  bool get isConnected => connected;

  @override
  bool get hasWalletSession => connected;

  @override
  BuildContext? get initializedContext => null;

  @override
  Future<void> initialize(
      BuildContext context, ExternalWalletModalCallbacks callbacks) async {}

  @override
  ExternalWalletModalSession? currentSession() => connected
      ? const ExternalWalletModalSession(
          address: 'made-up-outside-wallet',
          walletName: 'Test wallet',
          sessionIdentity: 'made-up',
          topic: null,
        )
      : null;

  @override
  Future<void> openModalView() {
    opened.add(Completer<void>());
    return opened.last.future;
  }

  @override
  Future<void> disconnect() async => connected = false;

  @override
  Future<void> disconnectSession(String topic) async => connected = false;

  @override
  Future<bool> dispatchEnvelope(String uri) async => false;

  @override
  String? solanaChainId() => null;

  @override
  ExternalWalletTransactionChainState transactionChainState() =>
      ExternalWalletTransactionChainState.devnet;

  @override
  Future<dynamic> requestSolana({
    required String method,
    required Map<String, dynamic> params,
    String? chainId,
  }) async =>
      null;
}

/// A page below, so the page under test can be left.
Future<void> _over(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(_app(const Scaffold(body: Text('below'))));
  unawaited(Navigator.of(tester.element(find.byType(Scaffold)))
      .push(MaterialPageRoute<void>(builder: (_) => page)));
  await _settle(tester);
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settle(tester);
}

void main() {
  installEmptySecureStorage();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApiService().setAuthTokenForTesting(null);
    _routes.clear();
  });

  late AppLocalizations l;
  setUpAll(() async {
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Finder problem(String text) =>
      find.widgetWithText(KubusProblemLine, text, skipOffstage: false);

  Widget pageOf(String page) =>
      page == 'sign-in' ? const SignInScreen() : const AuthMethodsPanel();

  Future<void> submit(WidgetTester tester, String page) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'person@example.invalid');
    await tester.enterText(fields.at(1), 'Password123');
    if (page != 'sign-in') await tester.enterText(fields.at(2), 'Password123');
    tester.widgetList<TextField>(fields).last.onSubmitted!('');
    await _settle(tester);
  }

  for (final page in ['sign-in', 'registration']) {
    // 1: the system's Back closes the email form before it leaves the page.
    testWidgets('$page: system Back closes the email form, not the page',
        (tester) async {
      await _over(tester, pageOf(page));
      await _tap(tester, find.text(l.authContinueWithEmail));
      await tester.enterText(
          find.byType(TextField).first, 'person@example.invalid');
      await _systemBack(tester);
      expect(find.byType(pageOf(page).runtimeType), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await _tap(tester, find.text(l.authContinueWithEmail));
      expect(find.text('person@example.invalid'), findsOneWidget);
      await _systemBack(tester);
      await _systemBack(tester);
      expect(find.text('below'), findsOneWidget);
    });

    // 3: a line about a try does not come back with the form.
    testWidgets('$page: an old problem line is gone when the form reopens',
        (tester) async {
      _serve((_) => _json({'success': false}, page == 'sign-in' ? 401 : 500));
      await _over(tester, pageOf(page));
      await _tap(tester, find.text(l.authContinueWithEmail));
      await submit(tester, page);
      expect(find.byType(KubusProblemLine), findsOneWidget);
      await _tap(tester, find.byKey(const Key('page_back')));
      await _tap(tester, find.text(l.authContinueWithEmail));
      expect(find.byType(KubusProblemLine), findsNothing);
      await tester.pump(const Duration(seconds: 20));
    });
  }

  // 2: Back out of a wallet that has not answered lets the request go.
  if (AppConfig.allowsDestination(AppDestination.wallet)) {
    testWidgets('Back discards a pending outside wallet connection',
        (tester) async {
      final signer = ExternalWalletSignerService.instance;
      final modal = _OpenModal();
      signer.replaceModalConnectorForTesting(modal);
      addTearDown(signer.disconnect);
      var requests = 0;
      _serve((_) {
        requests += 1;
        return _json({'success': false}, 404);
      });
      final wallet = WalletProvider(deferInit: true);
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const SignInScreen(), wallet: wallet));
      await _settle(tester);
      await _tap(tester, find.text(l.authUseWalletInstead));

      Future<void> connect() async {
        await _tap(
            tester,
            find.widgetWithText(KubusAuthMethodButton,
                l.connectWalletOptionWalletConnectTitle));
        // This build has no WalletConnect id, so the step shows no button.
        unawaited((tester.state(find.byType(ConnectWallet)) as dynamic)
            .debugConnectExternalWallet() as Future<void>);
        await _settle(tester);
      }

      await connect();
      expect(modal.opened, hasLength(1));
      await _systemBack(tester);
      for (final button in tester.widgetList<KubusAuthMethodButton>(
          find.descendant(
              of: find.byType(ConnectWallet),
              matching: find.byType(KubusAuthMethodButton)))) {
        expect(button.onPressed, isNotNull);
        expect(button.isLoading, isFalse);
      }

      // A new try asks the wallet again and does not wait on the old one.
      await connect();
      expect(modal.opened, hasLength(2));
      await _systemBack(tester);

      // The old chooser is approved late: nobody is bound or signed in.
      modal.connected = true;
      modal.opened.first.complete();
      await _settle(tester);
      expect(wallet.externalSignerAddress, isNull);
      expect((wallet.currentWalletAddress ?? ''), isEmpty);
      expect(signer.isConnected, isFalse);
      expect(requests, 0);
      expect(find.byType(KubusProblemLine), findsNothing);

      // Closing the whole step lets a waiting request go as well.
      modal.connected = false;
      await connect();
      expect(modal.opened, hasLength(3));
      await tester.pumpWidget(_app(const SizedBox(), wallet: wallet));
      await _settle(tester);
      modal.connected = true;
      modal.opened.last.complete();
      await _settle(tester);
      expect(wallet.externalSignerAddress, isNull);
      expect(signer.isConnected, isFalse);
      await tester.pump(const Duration(seconds: 100));
    });
  }

  // 7: with no mail on the way there is nothing to look for.
  testWidgets('the unsent mail state gives no advice about the mail',
      (tester) async {
    _serve((_) => _json({'success': false}, 500));
    await tester.pumpWidget(_app(const VerifyEmailScreen(
        email: 'person@example.invalid', mailNotSent: true)));
    await _settle(tester);
    expect(find.text(l.authVerifyEmailHighlightSpam), findsNothing);
    expect(find.text(l.authVerifyEmailHighlightSecure), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
        _app(const VerifyEmailScreen(email: 'person@example.invalid')));
    await _settle(tester);
    expect(find.text(l.authVerifyEmailHighlightSpam), findsOneWidget);
    expect(find.text(l.authVerifyEmailHighlightSecure), findsOneWidget);
  });

  // 6: said once.
  testWidgets('a changed password is said once', (tester) async {
    _serve((_) => _json({'success': true}));
    await tester
        .pumpWidget(_app(const ResetPasswordScreen(token: 'made-up-token')));
    await _settle(tester);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Password123');
    await tester.enterText(fields.at(1), 'Password123');
    tester.widgetList<TextField>(fields).last.onSubmitted!('');
    await _settle(tester);
    expect(find.text(l.authResetPasswordSuccessToast), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  // 9: the square stands on the first line at any text size.
  for (final scale in [1.0, 2.0]) {
    testWidgets('the problem square centres on the first line at ${scale}x',
        (tester) async {
      const words = 'A made-up sentence long enough to take a second line.';
      await tester.pumpWidget(_app(Builder(
          builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: const Scaffold(
                  body: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(width: 260, child: KubusProblemLine(words)),
                  ),
                ),
              ))));
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.byType(KubusProblemLine), matching: find.byType(RichText)));
      final first = paragraph
          .getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: 1),
              boxHeightStyle: BoxHeightStyle.max)
          .first;
      final lineCentre =
          paragraph.localToGlobal(Offset(0, (first.top + first.bottom) / 2)).dy;
      final square = tester.getRect(find.descendant(
          of: find.byType(KubusProblemLine),
          matching: find.byType(ColoredBox)));
      expect(square.center.dy, moreOrLessEquals(lineCentre, epsilon: 1.5));
    });
  }

  // 4: the server's wait is told, by the answer and by the app's own hold.
  // These come last: the app remembers the limit for this path.
  testWidgets('a limited resend says the wait on the verify page',
      (tester) async {
    var asked = 0;
    _serve((_) {
      asked += 1;
      return http.Response('Too many attempts.', 429,
          headers: {'retry-after': '120'});
    });
    await tester.pumpWidget(
        _app(const VerifyEmailScreen(email: 'person@example.invalid')));
    await _settle(tester);
    final button =
        find.widgetWithText(KubusButton, l.authVerifyEmailResendButton);
    await _tap(tester, button);
    expect(problem(l.authSendAgainInMinutes(2)), findsOneWidget);
    await _tap(tester, button);
    expect(problem(l.authSendAgainInMinutes(2)), findsOneWidget);
    expect(asked, 1);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a limited resend says the wait on secure account',
      (tester) async {
    BackendApiService().setAuthTokenForTesting('cached-token');
    _serve((_) => _json({
          'success': true,
          'data': {
            'hasEmail': true,
            'hasPassword': true,
            'email': 'person@example.invalid',
            'emailVerified': false,
            'emailAuthEnabled': true,
          }
        }));
    await tester.pumpWidget(_app(const SecureAccountScreen()));
    await _settle(tester);
    await _tap(tester, find.text(l.authVerifyEmailResendButton));
    expect(problem(l.authSendAgainInMinutes(2)), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });
}
