import 'dart:async';

import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/core/dialog_cover_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/forgot_password_screen.dart';
import 'package:art_kubus/screens/auth/reset_password_screen.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/auth/verify_email_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/pin_hashing.dart';
import 'package:art_kubus/services/security/pin_auth_service.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';
import 'package:art_kubus/widgets/security_gate_overlay.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';

class _Wallet extends WalletProvider {
  _Wallet({
    required this.pinStoreThrows,
    this.biometricsAvailable = false,
    super.pinAuthService,
  }) : super(deferInit: true);

  final bool pinStoreThrows;
  final bool biometricsAvailable;
  int biometricCalls = 0;

  /// Mirrors the swallowing variant: an unreadable store reads as "no PIN".
  @override
  Future<bool> hasPin() async => false;

  @override
  Future<bool> hasPinOrThrow() async {
    if (pinStoreThrows) throw StateError('secure storage unavailable');
    return true;
  }

  @override
  Future<PinVerifyResult> verifyPinDetailed(String pin) async =>
      const PinVerifyResult(PinVerifyOutcome.success);

  @override
  Future<bool> canUseBiometrics() async => biometricsAvailable;

  @override
  Future<BiometricAuthOutcome> authenticateWithBiometricsDetailed({
    String? localizedReason,
  }) async {
    biometricCalls += 1;
    return BiometricAuthOutcome.cancelled;
  }
}

Future<void> _pumpLockedOverlay(
  WidgetTester tester, {
  required _Wallet wallet,
  Locale locale = const Locale('en'),
}) async {
  final gate = SecurityGateProvider(promptCooldown: Duration.zero);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump();
    gate.dispose();
    wallet.dispose();
  });
  gate.bindDependencies(
    profileProvider: ProfileProvider(),
    walletProvider: wallet,
    notificationProvider: NotificationProvider(),
  );
  await gate.lock(SecurityLockReason.sensitiveAction);
  expect(gate.isLocked, isTrue);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<WalletProvider>.value(value: wallet),
        ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const SecurityGateOverlay(child: SizedBox.shrink()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// The overlay reads the PIN lockout from secure storage as soon as it opens.
/// Without a platform answer that read stays in flight, and the bounded
/// queue timeout in PinAuthService is still armed when the test ends. An empty
/// store answers immediately, so no timer outlives the test.
const MethodChannel _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

final _lock = find.byKey(const Key('security_lock_ground'));

Future<void> _pumpThrice(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
  }
}

class _StatefulSecondPage extends StatefulWidget {
  const _StatefulSecondPage();

  @override
  State<_StatefulSecondPage> createState() => _StatefulSecondPageState();
}

class _StatefulSecondPageState extends State<_StatefulSecondPage> {
  final TextEditingController input = TextEditingController();

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: TextField(
          key: const Key('second-page-input'),
          controller: input,
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, null);
  });

  testWidgets('an unreadable PIN store still offers the PIN field',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: true),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a readable store with a PIN shows the PIN field',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: false),
    );

    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the English lock description also fits the PIN path',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: false),
    );

    expect(find.text('App locked'), findsOneWidget);
    expect(find.text("Confirm it's you to continue."), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the Slovenian lock description also fits the PIN path',
      (tester) async {
    await _pumpLockedOverlay(
      tester,
      wallet: _Wallet(pinStoreThrows: false),
      locale: const Locale('sl'),
    );

    expect(find.text('Aplikacija je zaklenjena'), findsOneWidget);
    expect(find.text('Za nadaljevanje potrdi, da si to ti.'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('locked cover is opaque, blocks the page and owns focus',
      (tester) async {
    for (final size in <Size>[const Size(390, 844), const Size(1440, 900)]) {
      await tester.binding.setSurfaceSize(size);
      var backgroundPressed = 0;
      final gate = SecurityGateProvider(promptCooldown: Duration.zero);
      final wallet = _Wallet(pinStoreThrows: false);
      gate.bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: wallet,
        notificationProvider: NotificationProvider(),
      );
      await gate.lock(SecurityLockReason.sensitiveAction);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>(
                create: (_) => ThemeProvider()),
            ChangeNotifierProvider<LocaleProvider>(
                create: (_) => LocaleProvider()),
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            ChangeNotifierProvider<SecurityGateProvider>.value(value: gate),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: SecurityGateOverlay(
              child: Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => backgroundPressed += 1,
                    child: const Text('behind lock'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final cover = find.byKey(const Key('security_lock_ground'));
      expect(cover, findsOneWidget);
      expect(tester.getSize(cover), size);
      expect(
          find.byKey(const Key('security_lock_focus_scope')), findsOneWidget);
      expect(
        (tester
                .widget<FocusScope>(
                  find.byKey(const Key('security_lock_focus_scope')),
                )
                .focusNode! as FocusScopeNode)
            .traversalEdgeBehavior,
        TraversalEdgeBehavior.closedLoop,
      );
      expect(find.byType(LiquidGlassPanel), findsNothing);
      expect(find.text('behind lock'), findsOneWidget);

      await tester.tap(find.text('behind lock'), warnIfMissed: false);
      await tester.pump();
      expect(backgroundPressed, 0);
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  group('signing in from the lock', () {
    late _Wallet wallet;
    late SecurityGateProvider gate;
    late AppLocalizations words;

    /// The app with the lock over its navigator, as in main.dart.
    Future<void> pumpLockedApp(
      WidgetTester tester, {
      String language = 'en',
      Brightness brightness = Brightness.light,
      bool biometricsAvailable = false,
      bool lockOnStart = true,
      PinAuthService? pinAuthService,
    }) async {
      BackendApiService()
        ..resetCredentialStoreForTesting()
        ..setAuthTokenForTesting(null);
      addTearDown(() => BackendApiService().setAuthTokenForTesting(null));
      SharedPreferences.setMockInitialValues(<String, Object>{
        'user_id': 'user-1',
        'auth_onboarding_completed': true,
        'requirePin': true,
        'biometricAuth': biometricsAvailable,
        'useBiometricsOnUnlock': biometricsAvailable,
      });
      words = await AppLocalizations.delegate.load(Locale(language));
      wallet = _Wallet(
        pinStoreThrows: false,
        biometricsAvailable: biometricsAvailable,
        pinAuthService: pinAuthService,
      );
      gate = SecurityGateProvider(promptCooldown: Duration.zero);
      gate.bindDependencies(
        profileProvider: ProfileProvider(),
        walletProvider: wallet,
        notificationProvider: NotificationProvider(),
      );
      await gate.reloadSettings();
      if (lockOnStart) await gate.lock(SecurityLockReason.tokenExpired);
      final routes = DialogCoverObserver();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>(
                create: (_) => ThemeProvider()),
            ChangeNotifierProvider<LocaleProvider>(
                create: (_) => LocaleProvider()),
            ChangeNotifierProvider<WalletProvider>.value(value: wallet),
            ChangeNotifierProvider<SecurityGateProvider>(create: (_) => gate),
          ],
          child: MaterialApp(
            navigatorKey: appNavigatorKey,
            navigatorObservers: [routes],
            theme: ThemeData(brightness: brightness),
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => SecurityGateOverlay(
              routes: routes,
              child: child ?? const SizedBox.shrink(),
            ),
            onGenerateRoute: (settings) {
              final arguments = settings.arguments;
              if (settings.name == '/sign-in') {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const SignInScreen(),
                );
              }
              if (settings.name == '/forgot-password') {
                final email =
                    arguments is Map ? arguments['email']?.toString() : null;
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => ForgotPasswordScreen(initialEmail: email),
                );
              }
              if (settings.name == '/verify-email') {
                final email =
                    arguments is Map ? arguments['email']?.toString() : null;
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => VerifyEmailScreen(email: email),
                );
              }
              if (settings.name == '/reset-password') {
                final token =
                    arguments is Map ? arguments['token']?.toString() : null;
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => ResetPasswordScreen(token: token),
                );
              }
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => Scaffold(body: Text('page ${settings.name}')),
              );
            },
          ),
        ),
      );
      await _pumpThrice(tester);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pump();
        wallet.dispose();
      });
    }

    /// Presses a control that may stand below the test window's lower edge.
    Future<void> press(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await _pumpThrice(tester);
      await tester.tap(target);
    }

    Future<void> openSignIn(WidgetTester tester) async {
      await tester.tap(find.text(words.commonSignIn));
      await _pumpThrice(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(_lock, findsNothing);
    }

    testWidgets('a stalled lockout read stays single and logout stays bounded',
        (tester) async {
      var pinClock = DateTime.utc(2026, 12, 29);
      final lockoutReadStarted = Completer<void>();
      final releaseLockoutRead = Completer<void>();
      var lockoutReads = 0;
      final operations = <String>[];
      final values = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secureStorage, (call) async {
        final arguments =
            (call.arguments as Map?) ?? const <Object?, Object?>{};
        final key = arguments['key'] as String?;
        if (call.method == 'read' && key == PinAuthService.lockoutUntilMsKey) {
          lockoutReads += 1;
          if (!lockoutReadStarted.isCompleted) lockoutReadStarted.complete();
          await releaseLockoutRead.future;
          return values[key];
        }
        if (call.method == 'read') return values[key];
        if (call.method == 'write') {
          values[key!] = arguments['value'] as String;
          operations.add('write:$key');
          return null;
        }
        if (call.method == 'delete') {
          if (key != null) {
            operations.add('delete:$key');
            values.remove(key);
          }
          return null;
        }
        return null;
      });

      await pumpLockedApp(
        tester,
        pinAuthService: PinAuthService(
          store: SecureStoragePinStore(const FlutterSecureStorage()),
          operationTimeout: const Duration(milliseconds: 800),
          clock: () => pinClock,
        ),
      );
      try {
        expect(lockoutReadStarted.isCompleted, isTrue);
        expect(lockoutReads, 1);

        await tester.tap(find.text(words.settingsLogoutButton));
        await tester.pump();
        expect(gate.isLoggingOut, isTrue);
        // Frames keep coming, as they do for a person who waits.
        for (var i = 0; i < 30; i++) {
          pinClock = pinClock.add(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _pumpThrice(tester);

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(gate.isLoggingOut, isFalse);
        expect(lockoutReads, 1,
            reason: 'polling stops while logout is clearing local security');

        releaseLockoutRead.complete();
        await _pumpThrice(tester);
        await wallet.setPin('5678');
        final newHashWrite = operations.lastIndexOf(
          'write:${PinAuthService.pinHashKey}',
        );
        expect(newHashWrite, greaterThanOrEqualTo(0));
        expect(
          operations.skip(newHashWrite + 1),
          isNot(contains('delete:${PinAuthService.pinHashKey}')),
          reason: 'no expired queued deletion reaches the new PIN',
        );
        expect(values[PinAuthService.pinHashKey], isNotNull);
        expect(await wallet.matchesStoredPin('5678'), isTrue);
      } finally {
        if (!releaseLockoutRead.isCompleted) releaseLockoutRead.complete();
      }
    });

    testWidgets('closing the page leads back to the lock', (tester) async {
      final semantics = tester.ensureSemantics();
      var protectedRequestResolved = false;
      await pumpLockedApp(tester, biometricsAvailable: true);
      unawaited(gate.waitForResolution().then((_) {
        protectedRequestResolved = true;
      }));

      expect(_lock, findsOneWidget);
      expect(wallet.biometricCalls, 1);
      expect(find.bySemanticsLabel('page /'), findsNothing);
      await openSignIn(tester);
      expect(gate.isLocked, isTrue);
      expect(gate.isSigningInFromLock, isTrue);
      expect(find.text(words.commonSkip), findsNothing);
      expect(
          find.bySemanticsLabel(words.authContinueWithEmail), findsOneWidget);

      await tester.binding.handlePopRoute();
      await _pumpThrice(tester);
      expect(gate.isLocked, isTrue);
      expect(gate.isBusy, isFalse);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.isResolving, isTrue,
          reason: 'protected requests wait for the lock again');
      expect(protectedRequestResolved, isFalse);
      expect(find.byType(SignInScreen), findsNothing);
      expect(_lock, findsOneWidget);
      expect(find.bySemanticsLabel('page /'), findsNothing);
      expect(wallet.biometricCalls, 1, reason: 'asked by itself only once');

      await openSignIn(tester);
      expect(find.text(words.commonSkip), findsNothing);
      await tester.tap(find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      expect(gate.isLocked, isTrue);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.isResolving, isTrue);
      expect(protectedRequestResolved, isFalse);
      expect(find.byType(SignInScreen), findsNothing);
      expect(_lock, findsOneWidget);
      expect(find.text('page /main'), findsNothing);
      expect(wallet.biometricCalls, 1);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('password recovery replacements keep the lock sign-in attempt',
        (tester) async {
      await pumpLockedApp(tester);
      await openSignIn(tester);

      final navigation = appNavigatorKey.currentState!;
      final forgotRoute = navigation.pushNamed<void>('/forgot-password');
      await _pumpThrice(tester);
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(gate.isSigningInFromLock, isTrue);
      expect(_lock, findsNothing);

      final resetRoute = navigation.pushReplacementNamed<void, void>(
        '/reset-password',
        arguments: const {'token': 'synthetic-reset-token'},
      );
      await _pumpThrice(tester);
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      expect(gate.isSigningInFromLock, isTrue);
      expect(_lock, findsNothing);

      navigation.pop();
      await _pumpThrice(tester);
      await forgotRoute;
      await resetRoute;
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(gate.isSigningInFromLock, isTrue);
      expect(_lock, findsNothing);

      await tester.tap(find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.isResolving, isTrue);
      expect(_lock, findsOneWidget);
    });

    testWidgets('verification sign-in button returns above the lock',
        (tester) async {
      await pumpLockedApp(tester, biometricsAvailable: true);
      await openSignIn(tester);
      final verificationRoute = appNavigatorKey.currentState!.pushNamed<void>(
        '/verify-email',
        arguments: const {'email': 'unconfirmed@example.invalid'},
      );
      await _pumpThrice(tester);
      expect(find.byType(VerifyEmailScreen), findsOneWidget);

      await press(tester, find.text(words.commonSignIn));
      await _pumpThrice(tester);
      await verificationRoute;
      // The page that led here has left the screen.
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(gate.isSigningInFromLock, isTrue);
      expect(_lock, findsNothing);

      await tester.tap(find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.isResolving, isTrue);
      expect(wallet.biometricCalls, 1);
      expect(_lock, findsOneWidget);
    });

    testWidgets('returning from recovery keeps the page below the lock',
        (tester) async {
      await pumpLockedApp(tester, lockOnStart: false);
      final navigator = appNavigatorKey.currentState!;
      unawaited(navigator.push<void>(MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/second-page'),
        builder: (_) => const _StatefulSecondPage(),
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      tester
          .state<_StatefulSecondPageState>(find.byType(_StatefulSecondPage))
          .input
          .text = 'keep this page state';
      await tester.pump(const Duration(milliseconds: 600));

      await gate.lock(SecurityLockReason.tokenExpired);
      await tester.pump(const Duration(milliseconds: 600));
      await openSignIn(tester);
      final verificationRoute = navigator.pushNamed<void>(
        '/verify-email',
        arguments: const {'email': 'unconfirmed@example.invalid'},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await press(tester, find.text(words.commonSignIn));
      await _pumpThrice(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(VerifyEmailScreen), findsNothing);
      await verificationRoute;
      expect(find.byType(SignInScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(gate.isLocked, isTrue);
      expect(find.byKey(const Key('second-page-input')), findsOneWidget);

      BackendApiService().refreshAuthSessionForTesting(
        AccountSessionFixture.jwt(
          accountId: 'acc-lock-recovery',
          email: 'recovered@example.invalid',
        ),
      );
      final lockField =
          find.descendant(of: _lock, matching: find.byType(TextField));
      await tester.enterText(lockField, '1234');
      await tester.tap(
        find.descendant(of: _lock, matching: find.text(words.commonUnlock)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await _pumpThrice(tester);

      expect(_lock, findsNothing);
      expect(find.byType(_StatefulSecondPage), findsOneWidget);
      final secondPage = tester.state<_StatefulSecondPageState>(
        find.byType(_StatefulSecondPage),
      );
      expect(secondPage.input.text, 'keep this page state');
      expect(tester.takeException(), isNull);
    });

    testWidgets('reset password sign-in button returns above the lock',
        (tester) async {
      BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          '{"success":true}', 200,
          headers: const {'content-type': 'application/json'})));
      await pumpLockedApp(tester, biometricsAvailable: true);
      await openSignIn(tester);
      final resetRoute = appNavigatorKey.currentState!.pushNamed<void>(
        '/reset-password',
        arguments: const {'token': 'synthetic-reset-token'},
      );
      await _pumpThrice(tester);
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Password123');
      await tester.enterText(find.byType(TextField).last, 'Password123');
      await press(tester, find.text(words.authResetPasswordSubmitButton));
      await _pumpThrice(tester);
      expect(find.text(words.authResetPasswordSuccessToast), findsOneWidget);

      await press(tester, find.text(words.commonSignIn));
      await _pumpThrice(tester);
      await resetRoute;
      // The page that led here has left the screen.
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(gate.isSigningInFromLock, isTrue);
      expect(_lock, findsNothing);

      await tester.tap(find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.isResolving, isTrue);
      expect(wallet.biometricCalls, 1);
      expect(_lock, findsOneWidget);
    });

    testWidgets('forgot password sign-in button returns above the lock',
        (tester) async {
      BackendApiService().setHttpClient(MockClient((_) async => http.Response(
          '{"success":true}', 200,
          headers: const {'content-type': 'application/json'})));
      await pumpLockedApp(tester, biometricsAvailable: true);
      await openSignIn(tester);
      await press(tester, find.text(words.authContinueWithEmail));
      await _pumpThrice(tester);
      await press(tester, find.text(words.authForgotPasswordLink));
      await _pumpThrice(tester);
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      // The sign-in page and its own fields have left the screen.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.enterText(
          find.byType(TextField).first, 'reset@example.invalid');
      await press(tester, find.text(words.authForgotPasswordSendButton));
      await _pumpThrice(tester);
      expect(find.text(words.authForgotPasswordSentToast), findsOneWidget);

      await press(tester, find.text(words.commonSignIn));
      await _pumpThrice(tester);
      // The page that led here has left the screen.
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(gate.isSigningInFromLock, isTrue);
      expect(_lock, findsNothing);

      // The email step was open when they left: Back closes it first.
      await press(tester, find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      expect(gate.isSigningInFromLock, isTrue);
      expect(find.text(words.authContinueWithEmail), findsOneWidget);
      await tester.tap(find.byKey(const Key('page_back')));
      await _pumpThrice(tester);
      expect(gate.isSigningInFromLock, isFalse);
      expect(gate.isResolving, isTrue);
      expect(wallet.biometricCalls, 1);
      expect(_lock, findsOneWidget);
    });

    for (final language in const ['en', 'sl']) {
      for (final brightness in Brightness.values) {
        testWidgets(
            'the right PIN leads to sign-in and calls nothing wrong '
            '($language, ${brightness.name})', (tester) async {
          await pumpLockedApp(tester,
              language: language, brightness: brightness);

          await tester.enterText(find.byType(TextField), '1234');
          await tester.tap(find.text(words.commonUnlock));
          await _pumpThrice(tester);

          expect(find.byType(SignInScreen), findsOneWidget);
          expect(_lock, findsNothing);
          expect(gate.isLocked, isTrue);

          await tester.binding.handlePopRoute();
          await _pumpThrice(tester);
          expect(_lock, findsOneWidget);
          expect(find.byType(KubusProblemLine), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('a page that comes over sign-in is covered', (tester) async {
      await pumpLockedApp(tester);
      await openSignIn(tester);

      unawaited(appNavigatorKey.currentState!.pushNamed('/a/made-up'));
      await tester.pump();
      await _pumpThrice(tester);

      expect(find.text('page /a/made-up'), findsOneWidget);
      expect(_lock, findsOneWidget);
      await openSignIn(tester);
    });

    testWidgets('leaving sign-in for the app is covered', (tester) async {
      await pumpLockedApp(tester);
      await openSignIn(tester);

      unawaited(appNavigatorKey.currentState!
          .pushNamedAndRemoveUntil('/main', (_) => false));
      await tester.pump();
      await _pumpThrice(tester);

      expect(gate.isLocked, isTrue);
      expect(_lock, findsOneWidget);
    });

    testWidgets('a further step and a dialog of sign-in stay on show',
        (tester) async {
      await pumpLockedApp(tester);
      await openSignIn(tester);

      unawaited(appNavigatorKey.currentState!.push(SignInStepRoute<void>(
          builder: (_) => const Scaffold(body: Text('the code')))));
      await _pumpThrice(tester);
      expect(find.text('the code'), findsOneWidget);
      expect(_lock, findsNothing);

      unawaited(showDialog<void>(
        context: tester.element(find.text('the code')),
        builder: (_) => const Dialog(child: Text('a question')),
      ));
      await _pumpThrice(tester);
      expect(find.text('a question'), findsOneWidget);
      expect(_lock, findsNothing);
    });

    testWidgets('a sign-in that brought no session is covered again',
        (tester) async {
      await pumpLockedApp(tester);
      await openSignIn(tester);

      unawaited(gate.completeSignInFromLock());
      await _pumpThrice(tester);

      expect(gate.isLocked, isTrue);
      expect(gate.isBusy, isFalse);
      expect(_lock, findsOneWidget);
      await openSignIn(tester);
    });

    testWidgets('a completed sign-in opens the app', (tester) async {
      await pumpLockedApp(tester);
      await openSignIn(tester);

      BackendApiService()
          .refreshAuthSessionForTesting(AccountSessionFixture.jwt());
      await gate.completeSignInFromLock();
      unawaited(appNavigatorKey.currentState!
          .pushNamedAndRemoveUntil('/main', (_) => false));
      await tester.pump();
      await _pumpThrice(tester);

      expect(gate.isLocked, isFalse);
      expect(_lock, findsNothing);
      expect(find.text('page /main'), findsOneWidget);
    });
  });
}
