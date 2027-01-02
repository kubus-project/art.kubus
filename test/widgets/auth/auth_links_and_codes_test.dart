import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/core/app_route_observer.dart';
import 'package:art_kubus/core/shell_routes.dart';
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
import 'package:art_kubus/screens/onboarding/onboarding_flow_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/auth_redirect_controller.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/browser_session/browser_session_api.dart';
import 'package:art_kubus/services/browser_session/browser_session_controller.dart';
import 'package:art_kubus/services/browser_session/browser_session_lock_contract.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/post_auth_coordinator.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth/account_terms_line.dart';
import 'package:art_kubus/widgets/auth/post_auth_loading_screen.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/widgets/auth_methods_panel_sections.dart';
import 'package:art_kubus/widgets/common/kubus_stock_icon.dart';
import 'package:art_kubus/widgets/google_sign_in_web_button.dart';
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
import '../../support/account_session_fixture.dart';
import '../../support/qa_font_loader.dart';

/// The review of 23 December, one behaviour each.
Widget _app(Widget home,
        {ValueChanged<RouteSettings>? onRoute,
        Locale locale = const Locale('en'),
        Brightness brightness = Brightness.light,
        GlobalKey<NavigatorState>? navigatorKey,
        WalletProvider? wallet,
        ProfileProvider? profile}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WalletProvider>(
            create: (_) => wallet ?? WalletProvider(deferInit: true)),
        ChangeNotifierProvider(create: (_) => CacheProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider<ProfileProvider>(
          create: (_) => profile ?? ProfileProvider(),
        ),
        ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
        ChangeNotifierProvider(create: (_) => SecurityGateProvider()),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        navigatorObservers: <NavigatorObserver>[appRouteObserver],
        theme: ThemeData(brightness: brightness),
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

class _BrowserSessionApi implements BrowserSessionApi {
  BrowserSessionResult restoreResult = BrowserSessionResult.failure(
    BrowserSessionOutcome.invalid,
    statusCode: 401,
  );
  Completer<void>? restoreGate;
  int restoreCalls = 0;
  int logoutCalls = 0;

  @override
  Future<BrowserSessionResult> issue({required String loginToken}) async =>
      BrowserSessionResult.failure(BrowserSessionOutcome.notEligible);

  @override
  Future<BrowserSessionResult> logout() async {
    logoutCalls += 1;
    return BrowserSessionResult.success(
      {'success': true},
      statusCode: 200,
    );
  }

  @override
  Future<BrowserSessionResult> restore() async {
    restoreCalls += 1;
    await restoreGate?.future;
    return restoreResult;
  }
}

class _FailsSessionCredentialStore extends AuthCredentialStore {
  @override
  Future<bool> saveSession(String access, String? refresh) async {
    throw StateError('secure storage unavailable');
  }
}

class _ClosureReceiptReadFailureStore extends AuthCredentialStore {
  _ClosureReceiptReadFailureStore({this.holdRead = false});

  final bool holdRead;
  final Completer<void> readStarted = Completer<void>();
  final Completer<void> releaseRead = Completer<void>();
  int sessionWrites = 0;

  @override
  Future<String?> readClosureReceipt() async {
    if (!readStarted.isCompleted) readStarted.complete();
    if (holdRead) await releaseRead.future;
    throw StateError('closure receipt store unavailable');
  }

  @override
  Future<bool> saveSession(String access, String? refresh) async {
    sessionWrites += 1;
    return true;
  }
}

class _HeldSessionWriteStore extends AuthCredentialStore {
  final Completer<void> sessionWriteStarted = Completer<void>();
  final Completer<void> releaseSessionWrite = Completer<void>();
  int sessionWrites = 0;

  @override
  Future<bool> saveSession(String access, String? refresh) async {
    sessionWrites += 1;
    if (!sessionWriteStarted.isCompleted) sessionWriteStarted.complete();
    await releaseSessionWrite.future;
    return true;
  }
}

class _HeldProfileProvider extends ProfileProvider {
  final Completer<void> loadStarted = Completer<void>();
  final Completer<void> releaseLoad = Completer<void>();
  int loads = 0;

  @override
  Future<void> loadAuthenticatedProfile() async {
    loads += 1;
    if (loads == 1) {
      loadStarted.complete();
      await releaseLoad.future;
    }
  }
}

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
  Future<bool> ensureBackendSessionForActiveSigner({
    String? walletAddress,
    int? expectedAuthEpoch,
    bool allowUnauthenticatedSignIn = false,
  }) async {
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
    BackendApiService()
      ..debugSetBrowserSessionForTesting(null)
      ..resetCredentialStoreForTesting()
      ..setAuthTokenForTesting(null);
  });

  late AppLocalizations l;
  setUpAll(() async {
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Future<void> openLink(
    WidgetTester tester, {
    String? email,
    bool? isWebForTesting,
  }) async {
    await tester.pumpWidget(_app(VerifyEmailScreen(
      email: email,
      token: 'from-the-mail',
      isWebForTesting: isWebForTesting,
    )));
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

  testWidgets('a used link is not called verified from its query address',
      (tester) async {
    _serve((request) => request.url.path.endsWith('/email-status')
        ? _json({
            'success': true,
            'data': {'verified': true}
          })
        : _json({'success': false}, 400));
    await openLink(tester, email: 'person@example.invalid');

    expect(find.text(l.authVerifyLinkDeadLead), findsOneWidget);
    expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
  });

  testWidgets('a status answer cannot confirm an address edited while waiting',
      (tester) async {
    const asked = 'asked@example.invalid';
    const edited = 'edited@example.invalid';
    final response = Completer<http.Response>();
    String? requestedEmail;
    _serve((request) {
      requestedEmail = request.url.queryParameters['email'];
      return response.future;
    });
    await tester.pumpWidget(
      _app(const VerifyEmailScreen(email: asked)),
    );
    await _settle(tester);

    await tester.ensureVisible(find.text(l.authVerifyLinkOpened));
    await _settle(tester);
    await tester.tap(find.text(l.authVerifyLinkOpened));
    for (var i = 0; i < 32 && requestedEmail == null; i++) {
      await tester.pump();
    }
    expect(requestedEmail, asked);
    await tester.enterText(find.byType(TextField).first, edited);

    response.complete(_json({
      'success': true,
      'data': {'verified': true},
    }));
    await _settle(tester);

    expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
    expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        edited);
  });

  // A spent link cannot use its query address to claim that it was verified.
  for (final own in [true, false]) {
    testWidgets(
        'a used link of ${own ? 'the signed-in' : 'another'} account stays dead',
        (tester) async {
      final oldToken = AccountSessionFixture.jwt(
          accountId: 'acc-1',
          email: own ? 'Person@example.invalid' : 'other@example.invalid');
      BackendApiService().setAuthTokenForTesting(oldToken);
      addTearDown(AccountSessionFixture.end);
      var statusCalls = 0;
      _serve((request) {
        if (request.url.path.endsWith('/email-status')) {
          statusCalls += 1;
          return _json({
            'success': true,
            'data': {'verified': true}
          });
        }
        return _json({'success': false}, 400);
      });
      await openLink(tester, email: 'person@example.invalid');

      expect(find.text(l.authVerifyLinkDeadLead), findsOneWidget);
      expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
      expect(statusCalls, 0);
      expect(BackendApiService().getAuthToken(), oldToken);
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
    expect(find.text(l.authVerifyEmailChooseAccountBody), findsOneWidget);
    // It does not carry on by itself.
    await tester.pump(const Duration(seconds: 6));
    expect(pushed, isNull);
    expect(BackendApiService().authAccountKey, 'acc-1');
    await tester.tap(find.widgetWithText(
        KubusButton, l.authVerifyEmailContinueAs('other@example.invalid')));
    await _settle(tester);
    expect(BackendApiService().authAccountKey, 'acc-2');
  });

  testWidgets('a link query address cannot name the account or auto sign in',
      (tester) async {
    const serverEmail = 'sender@example.invalid';
    const queryEmail = 'named-by-link@example.invalid';
    RouteSettings? pushed;
    _serve((_) => _json({
          'success': true,
          'data': {
            'verified': true,
            'token': AccountSessionFixture.jwt(
                accountId: 'acc-server', email: serverEmail),
            'user': {'id': 'acc-server', 'email': serverEmail},
          },
        }));
    await tester.pumpWidget(_app(
      const VerifyEmailScreen(token: 'from-the-mail', email: queryEmail),
      onRoute: (settings) => pushed = settings,
    ));
    await _settle(tester);

    expect(BackendApiService().getAuthToken(), isNull);
    expect(find.textContaining(queryEmail), findsNothing);
    expect(find.textContaining(serverEmail), findsOneWidget);
    expect(
      find.widgetWithText(
        KubusButton,
        l.authVerifyEmailContinueAs(serverEmail),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6));
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(BackendApiService().getAuthToken(), isNull);
    await tester.tap(find.text(l.authVerifyEmailNotMe));
    await _settle(tester);
    expect(BackendApiService().getAuthToken(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().where((key) => '${prefs.get(key)}'.contains('sender@')),
      isEmpty,
    );
    expect((await BackendApiService().getCachedSecureAccountStatus()),
        isNot(containsPair('hasEmail', true)));
    expect(pushed?.name, '/main');
  });

  testWidgets('an answer without a session offers only to sign in',
      (tester) async {
    RouteSettings? pushed;
    _serve((_) => _json({
          'success': true,
          'data': {
            'verified': true,
            'user': {'id': 'acc-server', 'email': 'person@example.invalid'},
          },
        }));
    await tester.pumpWidget(_app(const VerifyEmailScreen(token: 'from-a-mail'),
        onRoute: (settings) => pushed = settings));
    await _settle(tester);

    expect(find.text(l.authVerifyEmailOtherAccountBody), findsOneWidget);
    expect(find.text(l.authVerifyEmailNotMe), findsNothing);
    await tester.tap(find.widgetWithText(KubusButton, l.commonSignIn));
    await _settle(tester);
    expect(pushed?.name, '/sign-in');
    expect(pushed?.arguments, {'email': 'person@example.invalid'});
  });

  for (final signedIn in ['nobody', 'the same person', 'somebody else']) {
    testWidgets('an address asked about here goes on, $signedIn signed in',
        (tester) async {
      if (signedIn != 'nobody') {
        BackendApiService().setAuthTokenForTesting(AccountSessionFixture.jwt(
            accountId: 'acc-1',
            email: signedIn == 'somebody else'
                ? 'other@example.invalid'
                : 'Person@example.invalid'));
        addTearDown(AccountSessionFixture.end);
      }
      RouteSettings? pushed;
      _serve((request) => request.url.path.endsWith('/email-status')
          ? _json({
              'success': true,
              'data': {'verified': true}
            })
          : _json({'success': false}, 404));
      await tester.pumpWidget(_app(
          const VerifyEmailScreen(email: 'person@example.invalid'),
          onRoute: (settings) => pushed = settings));
      await _settle(tester);
      await tester.ensureVisible(find.text(l.authVerifyLinkOpened));
      await tester.pump();
      await tester.tap(find.text(l.authVerifyLinkOpened));
      await _settle(tester);

      expect(find.text(l.authVerifyEmailOtherAccountBody),
          signedIn == 'somebody else' ? findsOneWidget : findsNothing);
      if (signedIn == 'the same person') {
        expect(find.text(l.authVerifyEmailContinue), findsOneWidget);
        return;
      }
      await tester.tap(find.text(
          signedIn == 'nobody' ? l.authVerifyEmailContinue : l.commonSignIn));
      await _settle(tester);
      expect(pushed?.name, '/sign-in');
      expect(pushed?.arguments, {'email': 'person@example.invalid'});
    });
  }

  testWidgets(
      'a matching active account still asks before adopting a mailed session',
      (tester) async {
    const email = 'same-account@example.invalid';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'secure_account_email': 'older@example.invalid',
      'secure_account_email_verified_v1': false,
      'secure_account_status_cache_v1':
          '{"accountId":"acc-same","email":"older@example.invalid",'
              '"emailVerified":false}',
      'secure_account_status_cache_ts_v1': 123,
    });
    final prefs = await SharedPreferences.getInstance();
    final previousStatus = <String, Object?>{
      'email': prefs.getString('secure_account_email'),
      'verified': prefs.getBool('secure_account_email_verified_v1'),
      'cache': prefs.getString('secure_account_status_cache_v1'),
      'timestamp': prefs.getInt('secure_account_status_cache_ts_v1'),
    };
    final oldToken = '${AccountSessionFixture.jwt(
      accountId: 'acc-same',
      email: email,
    )}old';
    final answeredToken = '${AccountSessionFixture.jwt(
      accountId: 'acc-same',
      email: email,
    )}new';
    BackendApiService().setAuthTokenForTesting(oldToken);
    addTearDown(AccountSessionFixture.end);
    _serve((_) => _json({
          'success': true,
          'data': {
            'token': answeredToken,
            'user': {
              'id': 'profile-same',
              'userId': 'acc-same',
              'email': email,
            },
            'securityStatus': {
              'hasEmail': true,
              'hasPassword': true,
              'email': email,
              'emailVerified': true,
              'emailAuthEnabled': true,
            },
          },
        }));

    await openLink(tester);

    expect(BackendApiService().getAuthToken(), oldToken);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.authVerifyEmailChooseAccountBody), findsOneWidget);
    expect(<String, Object?>{
      'email': prefs.getString('secure_account_email'),
      'verified': prefs.getBool('secure_account_email_verified_v1'),
      'cache': prefs.getString('secure_account_status_cache_v1'),
      'timestamp': prefs.getInt('secure_account_status_cache_ts_v1'),
    }, previousStatus);
    expect(
      find.widgetWithText(KubusButton, l.authVerifyEmailContinueAs(email)),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6));
    expect(BackendApiService().getAuthToken(), oldToken);
    await tester.tap(find.text(l.authVerifyEmailNotMe));
    await _settle(tester);
    expect(BackendApiService().getAuthToken(), oldToken);
    expect(<String, Object?>{
      'email': prefs.getString('secure_account_email'),
      'verified': prefs.getBool('secure_account_email_verified_v1'),
      'cache': prefs.getString('secure_account_status_cache_v1'),
      'timestamp': prefs.getInt('secure_account_status_cache_ts_v1'),
    }, previousStatus);
  });

  testWidgets('a sign-in-only draft asks before continuing a mailed session',
      (tester) async {
    const email = 'pending-sign-in@example.invalid';
    final guestEmailKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    final guestCreationKey = AccountIdentity.scopedKey(
      OnboardingStateService.pendingAccountCreationForVerificationKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{
      guestEmailKey: email,
      guestCreationKey: false,
    });
    var verificationCalls = 0;
    _serve((_) {
      verificationCalls += 1;
      return _json({
        'success': true,
        'data': {
          'verified': true,
          'token': AccountSessionFixture.jwt(
            accountId: 'acc-sign-in-only',
            email: email,
          ),
          'user': {
            'id': 'profile-sign-in-only',
            'userId': 'acc-sign-in-only',
            'email': email,
          },
        },
      });
    });

    await openLink(tester);

    expect(verificationCalls, 1);
    expect(BackendApiService().getAuthToken(), isNull);
    expect(find.text(l.authVerifyEmailChooseAccountBody), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(BackendApiService().getAuthToken(), isNull);
    await tester.tap(find.widgetWithText(
      KubusButton,
      l.authVerifyEmailContinueAs(email),
    ));
    await _settle(tester);
    expect(BackendApiService().authAccountKey, 'acc-sign-in-only');
  });

  testWidgets(
      'confirmed link with a failed session save offers sign-in without retrying the link',
      (tester) async {
    const email = 'confirmed-save-failed@example.invalid';
    await OnboardingStateService.rememberRegistrationAddress(email);
    BackendApiService()
        .resetCredentialStoreForTesting(store: _FailsSessionCredentialStore());
    var verificationCalls = 0;
    RouteSettings? pushed;
    _serve((_) {
      verificationCalls += 1;
      return _json({
        'success': true,
        'data': {
          'verified': true,
          'token': AccountSessionFixture.jwt(
            accountId: 'acc-save-failed',
            email: email,
          ),
          'user': {
            'id': 'profile-save-failed',
            'userId': 'acc-save-failed',
            'email': email,
          },
        },
      });
    });

    await tester.pumpWidget(
      _app(const VerifyEmailScreen(token: 'from-the-mail', email: email),
          onRoute: (settings) => pushed = settings),
    );
    await _settle(tester);

    expect(verificationCalls, 1);
    expect(BackendApiService().getAuthToken(), isNull);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.authVerifyEmailOtherAccountBody), findsOneWidget);
    await tester.tap(find.widgetWithText(KubusButton, l.commonSignIn));
    await _settle(tester);
    expect(pushed?.name, '/sign-in');
    expect(verificationCalls, 1);
  });

  testWidgets('accepted mailed session with failed storage returns to sign-in',
      (tester) async {
    const email = 'accepted-save-failed@example.invalid';
    BackendApiService()
        .resetCredentialStoreForTesting(store: _FailsSessionCredentialStore());
    await tester.pumpWidget(_app(EmailVerificationSuccessScreen(
      email: email,
      otherAccount: true,
      verificationResponse: {
        'data': {
          'token': AccountSessionFixture.jwt(
            accountId: 'acc-accepted-failed',
            email: email,
          ),
          'user': {
            'id': 'profile-accepted-failed',
            'userId': 'acc-accepted-failed',
            'email': email,
          },
        },
      },
      isWebForTesting: false,
    )));
    await _settle(tester);

    await tester.tap(find.widgetWithText(
      KubusButton,
      l.authVerifyEmailContinueAs(email),
    ));
    await _settle(tester);

    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.authVerifyEmailOtherAccountBody), findsOneWidget);
    expect(find.text(l.commonSignIn), findsOneWidget);
    expect(find.text(l.authVerifyEmailContinueAs(email)), findsNothing);
  });

  testWidgets('a closure receipt read failure shows confirmed sign-in recovery',
      (tester) async {
    const email = 'confirmed-receipt-failed@example.invalid';
    await OnboardingStateService.rememberRegistrationAddress(email);
    final receiptStore = _ClosureReceiptReadFailureStore();
    BackendApiService().resetCredentialStoreForTesting(store: receiptStore);
    var verificationCalls = 0;
    RouteSettings? signInRoute;
    _serve((_) {
      verificationCalls += 1;
      return _json({
        'success': true,
        'data': {
          'verified': true,
          'token': AccountSessionFixture.jwt(
            accountId: 'acc-receipt-failed',
            email: email,
          ),
          'user': {
            'id': 'profile-receipt-failed',
            'userId': 'acc-receipt-failed',
            'email': email,
          },
        },
      });
    });

    await tester.pumpWidget(
      _app(const VerifyEmailScreen(token: 'from-the-mail', email: email),
          onRoute: (settings) => signInRoute = settings),
    );
    await _settle(tester);

    expect(verificationCalls, 1);
    expect(receiptStore.sessionWrites, 0);
    expect(BackendApiService().getAuthToken(), isNull);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.commonSignIn), findsOneWidget);
    await tester.tap(find.widgetWithText(KubusButton, l.commonSignIn));
    await _settle(tester);
    expect(signInRoute?.name, '/sign-in');
    expect(verificationCalls, 1);
    expect(receiptStore.sessionWrites, 0);
  });

  testWidgets('a superseded closure receipt read cannot replace the new page',
      (tester) async {
    const email = 'superseded-receipt@example.invalid';
    await OnboardingStateService.rememberRegistrationAddress(email);
    final receiptStore = _ClosureReceiptReadFailureStore(holdRead: true);
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(store: receiptStore);
    var verificationCalls = 0;
    _serve((_) {
      verificationCalls += 1;
      return _json({
        'success': true,
        'data': {
          'verified': true,
          'token': AccountSessionFixture.jwt(
            accountId: 'acc-superseded-receipt',
            email: email,
          ),
          'user': {
            'id': 'profile-superseded-receipt',
            'userId': 'acc-superseded-receipt',
            'email': email,
          },
        },
      });
    });
    await tester.pumpWidget(
      _app(const VerifyEmailScreen(token: 'from-the-mail', email: email)),
    );
    await _settle(tester);
    expect(receiptStore.readStarted.isCompleted, isTrue);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final newerPage = navigator.push<void>(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/sign-in'),
      builder: (_) => const SignInScreen(),
    ));
    await tester.pump();
    final newerToken = AccountSessionFixture.jwt(
      accountId: 'acc-newer-page',
      email: 'newer@example.invalid',
    );
    api.refreshAuthSessionForTesting(newerToken);
    receiptStore.releaseRead.complete();
    await _settle(tester);

    expect(verificationCalls, 1);
    expect(receiptStore.sessionWrites, 0);
    expect(api.authAccountKey, 'acc-newer-page');
    expect(api.getAuthToken(), newerToken);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
    navigator.pop();
    await tester.pump();
    await newerPage;
  });

  testWidgets('a covered receipt failure replaces only its choice page',
      (tester) async {
    const email = 'covered-receipt@example.invalid';
    await OnboardingStateService.rememberRegistrationAddress(email);
    final receiptStore = _ClosureReceiptReadFailureStore(holdRead: true);
    BackendApiService().resetCredentialStoreForTesting(store: receiptStore);
    final response = <String, dynamic>{
      'success': true,
      'data': {
        'token': AccountSessionFixture.jwt(
          accountId: 'acc-covered-receipt',
          email: email,
        ),
        'user': {
          'id': 'profile-covered-receipt',
          'userId': 'acc-covered-receipt',
          'email': email,
        },
      },
    };
    await tester.pumpWidget(_app(EmailVerificationSuccessScreen(
      email: email,
      otherAccount: true,
      verificationResponse: response,
      isWebForTesting: false,
    )));
    await _settle(tester);
    await tester.tap(find.widgetWithText(
      KubusButton,
      l.authVerifyEmailContinueAs(email),
    ));
    await _settle(tester);
    expect(receiptStore.readStarted.isCompleted, isTrue);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final resetRoute = navigator.push<void>(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/reset-password'),
      builder: (_) => const ResetPasswordScreen(token: 'held-reset-token'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);

    receiptStore.releaseRead.complete();
    await _settle(tester);
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    navigator.pop();
    await resetRoute;
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.commonSignIn), findsOneWidget);
  });

  testWidgets('an accepted covered profile continues without another choice',
      (tester) async {
    const email = 'covered-profile@example.invalid';
    final profile = _HeldProfileProvider();
    final response = <String, dynamic>{
      'success': true,
      'data': {
        'token': AccountSessionFixture.jwt(
          accountId: 'acc-covered-profile',
          email: email,
        ),
        'user': {
          'id': 'profile-covered-profile',
          'userId': 'acc-covered-profile',
          'email': email,
        },
      },
    };
    final routes = <String?>[];
    await tester.pumpWidget(_app(
      EmailVerificationSuccessScreen(
        email: email,
        otherAccount: true,
        verificationResponse: response,
        isWebForTesting: false,
      ),
      profile: profile,
      onRoute: (settings) => routes.add(settings.name),
    ));
    await _settle(tester);
    await tester.tap(find.widgetWithText(
      KubusButton,
      l.authVerifyEmailContinueAs(email),
    ));
    await _settle(tester);
    expect(profile.loadStarted.isCompleted, isTrue);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final resetRoute = navigator.push<void>(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/reset-password'),
      builder: (_) => const ResetPasswordScreen(token: 'held-reset-token'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    profile.releaseLoad.complete();
    await _settle(tester);
    expect(find.byType(ResetPasswordScreen), findsOneWidget);

    navigator.pop();
    await resetRoute;
    await tester.pump(const Duration(milliseconds: 600));
    await _settle(tester);
    expect(find.text(l.authVerifyEmailContinueAs(email)), findsNothing);
    expect(profile.loads, 1);
    expect(routes.last, ShellRoutes.main);
  });

  for (final backPath in ['system', 'page']) {
    testWidgets(
        'accepted continuation blocks $backPath Back until it completes',
        (tester) async {
      const email = 'accepted-back@example.invalid';
      final profile = _HeldProfileProvider();
      final navigatorKey = GlobalKey<NavigatorState>();
      final routes = <String?>[];
      await tester.pumpWidget(_app(
        const Scaffold(body: Text('Earlier sign-in form')),
        profile: profile,
        navigatorKey: navigatorKey,
        onRoute: (settings) => routes.add(settings.name),
      ));
      await _settle(tester);

      final response = <String, dynamic>{
        'success': true,
        'data': {
          'token': AccountSessionFixture.jwt(accountId: 'acc-accepted-back'),
          'user': {
            'userId': 'acc-accepted-back',
            'email': email,
          },
        },
      };
      final successRoute = navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => EmailVerificationSuccessScreen(
            email: email,
            otherAccount: true,
            verificationResponse: response,
            isWebForTesting: false,
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text(l.authVerifyEmailContinueAs(email)));
      await _settle(tester);
      expect(profile.loadStarted.isCompleted, isTrue);

      if (backPath == 'system') {
        await tester.binding.handlePopRoute();
      } else {
        await _tapBack(tester);
      }
      await _settle(tester);
      expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
      expect(find.text('Earlier sign-in form'), findsNothing);

      profile.releaseLoad.complete();
      await _settle(tester);
      expect(find.byType(EmailVerificationSuccessScreen), findsNothing);
      expect(find.text('Earlier sign-in form'), findsNothing);
      expect(routes.last, ShellRoutes.main);
      expect(routes.where((route) => route == ShellRoutes.main).length, 1);
      expect(profile.loads, 1);
      await successRoute;
    });
  }

  testWidgets('a covered accepted save resumes once after Back',
      (tester) async {
    const email = 'covered-save@example.invalid';
    final credentialStore = _HeldSessionWriteStore();
    BackendApiService().resetCredentialStoreForTesting(store: credentialStore);
    final profile = _HeldProfileProvider();
    final routes = <String?>[];
    final navigatorKey = GlobalKey<NavigatorState>();
    final response = <String, dynamic>{
      'success': true,
      'data': {
        'token': AccountSessionFixture.jwt(
          accountId: 'acc-covered-save',
          email: email,
        ),
        'user': {
          'id': 'profile-covered-save',
          'userId': 'acc-covered-save',
          'email': email,
        },
      },
    };
    await tester.pumpWidget(_app(
      EmailVerificationSuccessScreen(
        email: email,
        otherAccount: true,
        verificationResponse: response,
        isWebForTesting: false,
      ),
      profile: profile,
      navigatorKey: navigatorKey,
      onRoute: (settings) => routes.add(settings.name),
    ));
    await _settle(tester);
    await tester.tap(find.widgetWithText(
      KubusButton,
      l.authVerifyEmailContinueAs(email),
    ));
    for (var i = 0;
        i < 12 && !credentialStore.sessionWriteStarted.isCompleted;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(credentialStore.sessionWriteStarted.isCompleted, isTrue);

    final navigator = navigatorKey.currentState!;
    final resetRoute = navigator.push<void>(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/reset-password'),
      builder: (_) => const ResetPasswordScreen(token: 'held-reset-token'),
    ));
    await tester.pump();
    // A pushed page is offstage for its first frame.
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ResetPasswordScreen), findsOneWidget);

    credentialStore.releaseSessionWrite.complete();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(profile.loadStarted.isCompleted, isFalse,
        reason: 'profile work waits until the accepted page is uncovered');
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await resetRoute;
    for (var i = 0; i < 12 && !profile.loadStarted.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(profile.loadStarted.isCompleted, isTrue);
    profile.releaseLoad.complete();
    await _settle(tester);

    expect(credentialStore.sessionWrites, 1);
    expect(find.text(l.authVerifyEmailContinueAs(email)), findsNothing);
    expect(profile.loads, 1);
    expect(routes.last, ShellRoutes.main);
  });

  testWidgets('web restore finds the other account before spending the link',
      (tester) async {
    const linkEmail = 'link-account@example.invalid';
    const tabEmail = 'tab-account@example.invalid';
    final tabToken = AccountSessionFixture.jwt(
      accountId: 'acc-tab',
      email: tabEmail,
    );
    final linkToken = AccountSessionFixture.jwt(
      accountId: 'acc-link',
      email: linkEmail,
    );
    final browser = _BrowserSessionApi()
      ..restoreGate = Completer<void>()
      ..restoreResult = BrowserSessionResult.success({
        'success': true,
        'data': {
          'token': tabToken,
          'user': {'id': 'acc-tab', 'email': tabEmail},
        },
      });
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
      ..debugSetBrowserSessionForTesting(
        BrowserSessionController(
          api: browser,
          lock: InProcessBrowserSessionLock(),
        ),
        isWeb: () => true,
      );
    addTearDown(() => api.debugSetBrowserSessionForTesting(null));
    await OnboardingStateService.rememberRegistrationAddress(linkEmail);
    var verificationCalls = 0;
    _serve((_) {
      verificationCalls += 1;
      return _json({
        'success': true,
        'data': {
          'token': linkToken,
          'user': {'id': 'acc-link', 'email': linkEmail},
        },
      });
    });

    await openLink(tester, isWebForTesting: true);

    expect(browser.restoreCalls, 1);
    expect(verificationCalls, 0,
        reason: 'restore must settle before the one-time token is spent');
    browser.restoreGate!.complete();
    await _settle(tester);
    expect(verificationCalls, 1);
    expect(api.authAccountKey, 'acc-tab');
    expect(api.getAuthToken(), tabToken);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.authVerifyEmailChooseAccountBody), findsOneWidget);
    expect(browser.logoutCalls, 0);
    expect(find.textContaining(tabEmail), findsNothing);
    expect(find.textContaining(linkEmail), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(api.getAuthToken(), tabToken);
  });

  testWidgets('web Continue as revokes the old cookie before adopting the link',
      (tester) async {
    const linkEmail = 'chosen-account@example.invalid';
    final oldToken = AccountSessionFixture.jwt(
      accountId: 'acc-old-tab',
      email: 'old-tab@example.invalid',
    );
    final linkToken = AccountSessionFixture.jwt(
      accountId: 'acc-chosen',
      email: linkEmail,
    );
    final browser = _BrowserSessionApi();
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
      ..debugSetBrowserSessionForTesting(
        BrowserSessionController(
          api: browser,
          lock: InProcessBrowserSessionLock(),
        ),
        isWeb: () => true,
      )
      ..setAuthTokenForTesting(oldToken);
    addTearDown(() => api.debugSetBrowserSessionForTesting(null));
    _serve((_) => _json({'success': false}, 404));
    await tester.pumpWidget(_app(EmailVerificationSuccessScreen(
      email: linkEmail,
      otherAccount: true,
      verificationResponse: {
        'success': true,
        'data': {
          'token': linkToken,
          'user': {
            'id': 'profile-chosen',
            'userId': 'acc-chosen',
            'email': linkEmail,
          },
          'securityStatus': {
            'hasEmail': true,
            'hasPassword': true,
            'email': linkEmail,
            'emailVerified': true,
            'emailAuthEnabled': true,
          },
        },
      },
      isWebForTesting: true,
    )));
    await _settle(tester);

    expect(api.getAuthToken(), oldToken);
    await tester.tap(
      find.widgetWithText(KubusButton, l.authVerifyEmailContinueAs(linkEmail)),
    );
    await _settle(tester);

    expect(browser.logoutCalls, 1);
    expect(api.authAccountKey, 'acc-chosen');
    expect(api.getAuthToken(), linkToken);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('secure_account_email'), linkEmail);
    expect(prefs.getBool('secure_account_email_verified_v1'), isTrue);
  });

  for (final linkOwnerMatches in const [true, false]) {
    const linkOwner = 'acc-link-owner';
    final accountId = linkOwnerMatches ? linkOwner : 'acc-link-other';
    testWidgets(
        linkOwnerMatches
            ? 'Continue as resumes the matching account wallet setup'
            : 'Continue as does not inherit another account wallet setup',
        (tester) async {
      const email = 'wallet-link-confirm@example.invalid';
      final prefs = await SharedPreferences.getInstance();
      await OnboardingStateService.markAccountLinkStarted(
        prefs: prefs,
        userId: linkOwner,
      );
      if (!linkOwnerMatches) {
        await OnboardingStateService.saveCapabilityScope(
          'accountOnly',
          prefs: prefs,
        );
        final scopeKey = OnboardingStateService.buildAuthOnboardingScopeKey(
          walletAddress: null,
          userId: accountId,
        )!;
        await OnboardingStateService.markAuthOnboardingPending(
          prefs: prefs,
          scopeKey: scopeKey,
        );
      }
      _serve((request) => _json({
            'success': true,
            'data': {
              'id': 'profile-row-$accountId',
              'userId': accountId,
              'username': '',
              'displayName': '',
              'walletAddress': '',
              'email': email,
              'createdAt': '2026-01-01T00:00:00Z',
              'updatedAt': '2026-01-01T00:00:00Z',
            },
          }));

      final response = <String, dynamic>{
        'success': true,
        'data': {
          'token': AccountSessionFixture.jwt(
            accountId: accountId,
            email: email,
          ),
          'user': {
            'id': 'profile-row-$accountId',
            'userId': accountId,
            'email': email,
          },
        },
      };
      final routes = <String?>[];
      await tester.pumpWidget(_app(
        EmailVerificationSuccessScreen(
          email: email,
          otherAccount: true,
          verificationResponse: response,
          isWebForTesting: false,
        ),
        onRoute: (settings) => routes.add(settings.name),
      ));
      await _settle(tester);
      await tester.tap(find.widgetWithText(
        KubusButton,
        l.authVerifyEmailContinueAs(email),
      ));
      await _settle(tester);

      expect(BackendApiService().authAccountKey, accountId);
      if (linkOwnerMatches) {
        final flow = tester.widget<OnboardingFlowScreen>(
          find.byType(OnboardingFlowScreen),
        );
        expect(flow.initialStepId, 'walletConnect');
        expect(flow.requiresWalletSetup, isTrue);
      } else {
        // Its own journey asked for an account only, and that one is there.
        expect(find.byType(OnboardingFlowScreen), findsNothing);
        expect(routes.last, ShellRoutes.main);
      }
    });
  }

  testWidgets(
      'web without a browser session adopts only its local registration',
      (tester) async {
    const email = 'web-registration@example.invalid';
    final token = AccountSessionFixture.jwt(accountId: 'acc-web', email: email);
    final browser = _BrowserSessionApi();
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
      ..debugSetBrowserSessionForTesting(
        BrowserSessionController(
          api: browser,
          lock: InProcessBrowserSessionLock(),
        ),
        isWeb: () => true,
      );
    addTearDown(() => api.debugSetBrowserSessionForTesting(null));
    final pendingKey = AccountIdentity.scopedKey(
      OnboardingStateService.verificationEmailDraftKey,
      accountKey: OnboardingStateService.guestDraftScopeKey,
    )!;
    SharedPreferences.setMockInitialValues(<String, Object>{pendingKey: email});
    _serve((_) => _json({
          'success': true,
          'data': {
            'token': token,
            'user': {'id': 'acc-web', 'email': email},
          },
        }));

    await openLink(
      tester,
      email: 'untrusted@example.invalid',
      isWebForTesting: true,
    );

    expect(browser.restoreCalls, 1);
    expect(browser.logoutCalls, 1);
    expect(api.authAccountKey, 'acc-web');
    expect(api.getAuthToken(), token);
    expect(find.textContaining('untrusted@example.invalid'), findsNothing);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
  });

  testWidgets('a timed-out web restore confirms the link without adopting it',
      (tester) async {
    const email = 'unsettled-link@example.invalid';
    final token =
        AccountSessionFixture.jwt(accountId: 'acc-unsettled', email: email);
    final browser = _BrowserSessionApi()
      ..restoreGate = Completer<void>()
      ..restoreResult = BrowserSessionResult.success({
        'success': true,
        'data': {
          'token': AccountSessionFixture.jwt(
            accountId: 'acc-tab-late',
            email: 'late-tab@example.invalid',
          ),
          'user': {
            'id': 'acc-tab-late',
            'email': 'late-tab@example.invalid',
          },
        },
      });
    final api = BackendApiService()
      ..resetCredentialStoreForTesting(store: AuthCredentialStore(web: true))
      ..debugSetBrowserSessionForTesting(
        BrowserSessionController(
          api: browser,
          lock: InProcessBrowserSessionLock(),
        ),
        isWeb: () => true,
      )
      ..debugSetBrowserSessionWaitsForTesting(
        restore: const Duration(milliseconds: 20),
        operation: const Duration(seconds: 1),
      );
    addTearDown(() {
      final restoreGate = browser.restoreGate;
      if (restoreGate != null && !restoreGate.isCompleted) {
        restoreGate.complete();
      }
      api.debugSetBrowserSessionForTesting(null);
    });
    await OnboardingStateService.rememberRegistrationAddress(email);
    var verificationCalls = 0;
    _serve((_) {
      verificationCalls += 1;
      return _json({
        'success': true,
        'data': {
          'token': token,
          'user': {'id': 'acc-unsettled', 'email': email},
        },
      });
    });

    await openLink(tester, isWebForTesting: true);

    expect(api.browserSessionRestoreUnavailable, isTrue);
    expect(verificationCalls, 1);
    expect(api.getAuthToken(), isNull);
    expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
    expect(find.text(l.authVerifyEmailChooseAccountBody), findsOneWidget);
    expect(find.textContaining(email), findsOneWidget);
    expect(browser.logoutCalls, 0);
    await tester.pump(const Duration(seconds: 6));
    expect(api.getAuthToken(), isNull);
    browser.restoreGate!.complete();
    await _settle(tester);
    expect(api.getAuthToken(), isNull);
    expect(api.authAccountKey, isEmpty);
    expect(verificationCalls, 1);
    expect(browser.logoutCalls, 0);
  });

  test('mailed-link account choices use English and Slovene ti copy', () async {
    final english = await AppLocalizations.delegate.load(const Locale('en'));
    final slovene = await AppLocalizations.delegate.load(const Locale('sl'));

    expect(english.authVerifyEmailContinueAs('oseba@example.si'),
        'Continue as oseba@example.si');
    expect(english.authVerifyEmailNotMe, 'Not me');
    expect(slovene.authVerifyEmailContinueAs('oseba@example.si'),
        'Nadaljuj kot oseba@example.si');
    expect(slovene.authVerifyEmailNotMe, 'To nisem jaz');
    expect(english.authVerifyEmailChooseAccountBody,
        'This address is confirmed. Do you want to continue with this account?');
    expect(slovene.authVerifyEmailChooseAccountBody,
        'Ta naslov je potrjen. Želiš nadaljevati s tem računom?');
  });

  for (final kept in [
    'on New account',
    'in the introduction',
    'before 0.8.10'
  ]) {
    testWidgets('a registration started here $kept is signed in by its link',
        (tester) async {
      const email = 'started-here@example.invalid';
      final prefs = await SharedPreferences.getInstance();
      final form = OnboardingStateService.registrationKey();
      switch (kept) {
        case 'on New account':
          await OnboardingStateService.rememberRegistrationAddress(
              'Started-Here@example.invalid');
        case 'in the introduction':
          await OnboardingStateService.saveRegistrationDraft(prefs, form, {
            OnboardingStateService.verificationEmailDraftKey: email,
            OnboardingStateService.pendingAccountCreationForVerificationKey:
                true,
          });
        default:
          await prefs.setString(
              AccountIdentity.scopedKey(
                OnboardingStateService.verificationEmailDraftKey,
                accountKey: OnboardingStateService.guestDraftScopeKey,
              )!,
              email);
      }
      _serve((_) => _json({
            'success': true,
            'data': {
              'verified': true,
              'token': AccountSessionFixture.jwt(
                  accountId: 'acc-started', email: email),
              'user': {
                'id': 'profile-row',
                'userId': 'acc-started',
                'email': 'Started-Here@example.invalid',
              },
              'securityStatus': {
                'hasEmail': true,
                'hasPassword': true,
                'email': 'Started-Here@example.invalid',
                'emailVerified': true,
                'emailAuthEnabled': true,
              },
            },
          }));

      await tester.pumpWidget(_app(const VerifyEmailScreen(
        token: 'from-the-mail',
        email: 'untrusted@example.invalid',
      )));
      await _settle(tester);

      expect(BackendApiService().authAccountKey, 'acc-started');
      expect(find.textContaining('untrusted@example.invalid'), findsNothing);
      expect(find.byType(EmailVerificationSuccessScreen), findsOneWidget);
      expect(find.text(l.authVerifyEmailContinueNow), findsOneWidget);
      expect(find.text(l.authVerifyEmailNotMe), findsNothing);
      expect(prefs.getBool('secure_account_email_verified_v1'), isTrue);
      // The form waits for the introduction; a bare address has done its work.
      expect(
        prefs.getKeys().where((key) => key.startsWith('onboarding_registr')),
        kept == 'in the introduction' ? [form] : isEmpty,
      );
    });
  }

  for (final language in ['en', 'sl']) {
    for (final brightness in Brightness.values) {
      testWidgets(
          'the question fits a phone with a long address '
          '($language, ${brightness.name})', (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const email =
            'a-very-long-first-and-last-name.of-a-person@museum.example.invalid';
        final words = await AppLocalizations.delegate.load(Locale(language));
        await tester.pumpWidget(_app(
          const EmailVerificationSuccessScreen(
            email: email,
            otherAccount: true,
            verificationResponse: {
              'data': {
                'token': 'made-up',
                'user': {'userId': 'acc-2', 'email': email},
              },
            },
          ),
          locale: Locale(language),
          brightness: brightness,
        ));
        await _settle(tester);

        expect(
            find.text(words.authVerifyEmailChooseAccountBody), findsOneWidget);
        final choice = find.text(words.authVerifyEmailContinueAs(email));
        await tester.ensureVisible(choice);
        expect(tester.renderObject<RenderParagraph>(choice).didExceedMaxLines,
            isFalse);
        await tester.ensureVisible(find.text(words.authVerifyEmailNotMe));
        expect(tester.takeException(), isNull);
      });
    }
  }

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
    expect(find.text(l.authVerifyEmailChooseAccountBody), findsOneWidget);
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

  // N312, N347: the link stands under the ways in, the terms close the page,
  // in the same order as after the e-mail and the wallet.
  testWidgets(
      'the Google gate: other options at the left edge, the terms after them',
      (tester) async {
    final wallet = WalletProvider(deferInit: true);
    addTearDown(wallet.dispose);
    await tester.pumpWidget(_app(
      Scaffold(
        body: SizedBox(
          width: 400,
          child: AuthMethodsPanelRegistrationMethods(
            embedded: false,
            colorScheme: ThemeData.light().colorScheme,
            roles: KubusColorRoles.light,
            showCompactEmailForm: false,
            showInlineWalletFlow: false,
            enableWallet: true,
            enableEmail: true,
            enableGoogle: true,
            isGoogleSubmitting: false,
            showPreferredGoogleContinuation: true,
            emailFormShell: const SizedBox.shrink(),
            inlineWalletSurface: const SizedBox.shrink(),
            onShowCompactEmailForm: () {},
            onShowConnectWalletModal: () {},
            onGooglePressed: () {},
            onRevealAllRegistrationMethods: () {},
            onWebGoogleAuthResult: (_) async {},
            onWebGoogleAuthError: (_) {},
          ),
        ),
      ),
      wallet: wallet,
    ));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(AuthMethodsPanelRegistrationMethods)),
    )!;
    final link = find.widgetWithText(TextButton, l10n.authShowOtherOptions);
    final terms = find.byType(AccountTermsLine);
    expect(
      tester.getTopLeft(link).dx,
      closeTo(tester.getTopLeft(terms).dx, 0.1),
    );
    expect(
      tester.getTopLeft(link).dy,
      greaterThan(tester.getBottomLeft(find.byType(GoogleSignInWebButton)).dy),
    );
    expect(
      tester.getTopLeft(terms).dy,
      greaterThanOrEqualTo(tester.getBottomRight(link).dy),
    );
  });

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
                  onPressed: () {},
                  leading: const KubusStockIcon(Icons.key),
                  label: label),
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
              .widget<TextButton>(
                  find.widgetWithText(TextButton, l.authShowOtherOptions))
              .onPressed,
          isNull);
      final otherOptions =
          find.widgetWithText(TextButton, l.authShowOtherOptions);
      expectAction(tester, l.authShowOtherOptions, off: true);
      expect(
        tester.getTopLeft(otherOptions).dx,
        closeTo(tester.getTopLeft(find.byType(KubusAuthMethodButton).first).dx,
            0.1),
      );
      expect(
        tester.getTopLeft(otherOptions).dy,
        greaterThanOrEqualTo(
          tester.getBottomRight(find.byType(KubusAuthMethodButton).last).dy,
        ),
      );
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
