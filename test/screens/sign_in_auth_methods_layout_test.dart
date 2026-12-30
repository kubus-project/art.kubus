import 'dart:io';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/providers/security_gate_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/web3/wallet/connectwallet_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/google_auth_service.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/auth_methods_panel_sections.dart';
import 'package:art_kubus/widgets/analytics_consent_prompt.dart';
import 'package:art_kubus/widgets/auth_entry_controls.dart';
import 'package:art_kubus/widgets/google_sign_in_button.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_auth_method_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';

Widget _buildApp({
  required Widget child,
  ThemeMode themeMode = ThemeMode.light,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  Map<String, WidgetBuilder> routes = const <String, WidgetBuilder>{},
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<WalletProvider>(
        create: (_) => WalletProvider(deferInit: true),
      ),
      ChangeNotifierProvider<CacheProvider>(create: (_) => CacheProvider()),
      ChangeNotifierProvider<ProfileProvider>(create: (_) => ProfileProvider()),
      ChangeNotifierProvider<SavedItemsProvider>(
        create: (_) => SavedItemsProvider(),
      ),
      ChangeNotifierProvider<SecurityGateProvider>(
        create: (_) => SecurityGateProvider(),
      ),
      ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routes: routes,
      themeMode: themeMode,
      theme: ThemeData.light(useMaterial3: true),
      darkTheme: ThemeData.dark(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: child),
      ),
    ),
  );
}

Future<void> _setSurfaceSize(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() async => tester.binding.setSurfaceSize(null));
}

Size _authButtonSize(WidgetTester tester, String label) {
  return tester.getSize(find.widgetWithText(ElevatedButton, label));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting(null);
    BackendApiService().setHttpClient(
      MockClient((_) async => http.Response('{}', 500)),
    );
    GoogleAuthService().setSignInOverrideForTesting(null);
  });

  tearDown(() {
    GoogleAuthService().setSignInOverrideForTesting(null);
    BackendApiService().setAuthTokenForTesting(null);
  });

  test('refused email copy names only enabled sign-in alternatives', () async {
    for (final locale in const [Locale('en'), Locale('sl')]) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final cases = [
        (false, false, l10n.authEmailSignInMismatch),
        (true, false, l10n.authEmailSignInMismatchWithGoogle),
        (false, true, l10n.authEmailSignInMismatchWithWalletOnly),
        (true, true, l10n.authEmailSignInMismatchWithWallet),
      ];
      for (final (google, wallet, expected) in cases) {
        expect(
          AuthEmailSignInAlternatives(
            googleEnabled: google,
            walletEnabled: wallet,
          ).refusedEmailSignInMessage(l10n),
          expected,
          reason:
              'locale ${locale.languageCode}, Google=$google, wallet=$wallet',
        );
      }
    }
  });

  Future<void> setAuthFailure(int statusCode, {String? errorCode}) async {
    final body = errorCode == null ? '{}' : '{"errorCode":"$errorCode"}';
    BackendApiService().setHttpClient(
      MockClient((_) async => http.Response(
            body,
            statusCode,
            headers: const {'content-type': 'application/json'},
          )),
    );
  }

  Future<void> openEmailAndSubmit(
    WidgetTester tester,
    AppLocalizations l10n,
  ) async {
    await tester.tap(find.text(l10n.authContinueWithEmail));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'person@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'password-for-test');
    await tester.tap(find.text(l10n.authSignInWithEmail));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> openGoogleAndSubmit(
    WidgetTester tester,
    AppLocalizations l10n,
  ) async {
    GoogleAuthService().setSignInOverrideForTesting(
      () async => GoogleAuthResult(
        idToken: 'fake-google-token',
        email: 'person@example.test',
        displayName: 'Test Person',
      ),
    );
    await tester.tap(find.text(l10n.authContinueWithGoogleLabel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> submitWebGoogleResult(WidgetTester tester) async {
    final state = tester.state(find.byType(SignInScreen)) as dynamic;
    await state.debugHandleWebGoogleAuthResult(
      GoogleAuthResult(
        idToken: 'fake-google-token',
        email: 'person@example.test',
        displayName: 'Test Person',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<AppLocalizations> pumpSignIn(
    WidgetTester tester,
    Locale locale,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildApp(
        child: const SignInScreen(embedded: true),
        locale: locale,
      ),
    );
    await tester.pump();
    return AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;
  }

  testWidgets('Google and email methods are visible immediately',
      (tester) async {
    await _setSurfaceSize(tester, const Size(390, 844));

    await tester.pumpWidget(
      _buildApp(child: const SignInScreen(embedded: true)),
    );
    await tester.pump();

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
    expect(find.text('Use wallet'),
        AppConfig.enableWeb3 ? findsOneWidget : findsNothing);
    expect(find.text('Show other options'), findsNothing);
  });

  for (final height in const <double>[640, 900]) {
    testWidgets(
        'desktop sign-in reserves the measured consent overlay at $height',
        (tester) async {
      final size = Size(1440, height);
      await _setSurfaceSize(tester, size);
      tester.view.viewPadding = const FakeViewPadding(bottom: 24);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final consent = OptionalAnalyticsConsent.forTesting(
        preferencesGetter: SharedPreferences.getInstance,
        familyContextGetter: () => null,
      );
      addTearDown(consent.dispose);

      await tester.pumpWidget(
        _buildApp(
          child: AnalyticsConsentHost(
            consent: consent,
            collectionPossible: () => true,
            child: const SignInScreen(
              redirectRoute: '/guest-destination',
            ),
          ),
          size: size,
          textScale: 2,
          routes: <String, WidgetBuilder>{
            '/guest-destination': (_) => const Scaffold(
                  body: Text('guest destination'),
                ),
          },
        ),
      );
      await tester.runAsync(() => consent.refresh());
      await tester.pumpAndSettle();

      final reserve = find.byKey(
        const ValueKey<String>('auth-entry-consent-reserve'),
      );
      final measured = find.byKey(
        const ValueKey<String>('analytics-consent-measured-overlay'),
      );
      final card =
          find.byKey(const ValueKey<String>('analytics-consent-prompt'));
      final skip = find.text('Skip');
      expect(reserve, findsOneWidget);
      expect(measured, findsOneWidget);
      expect(card, findsOneWidget);
      expect(tester.getSize(reserve).height, greaterThan(0));
      expect(tester.getSize(reserve).height, tester.getSize(measured).height);
      await tester.ensureVisible(skip);
      await tester.pump();
      expect(skip.hitTestable(), findsOneWidget);
      expect(tester.getRect(skip).bottom,
          lessThanOrEqualTo(tester.getRect(card).top));

      await tester.tap(skip);
      await tester.pumpAndSettle();
      expect(find.text('guest destination'), findsOneWidget);
      expect(consent.needsChoice, isTrue);
      expect(consent.choiceStored, isFalse);
    });
  }

  testWidgets('Google loading state disables interaction and shows progress',
      (tester) async {
    var pressed = false;

    await tester.pumpWidget(
      _buildApp(
        child: GoogleSignInButton(
          onPressed: () async {
            pressed = true;
          },
          isLoading: true,
          colorScheme: ThemeData.light().colorScheme,
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text && (widget.data ?? '').startsWith('Connecting'),
      ),
      findsOneWidget,
    );
    expect(find.byType(InlineLoading), findsOneWidget);

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull);

    await tester.tap(find.byType(GoogleSignInButton));
    await tester.pump();
    expect(pressed, isFalse);
  });

  testWidgets('Kubus auth method buttons use fixed full-width metrics',
      (tester) async {
    await tester.pumpWidget(
      _buildApp(
        child: const SizedBox(
          width: 320,
          child: KubusAuthMethodButton(
            onPressed: null,
            icon: Icons.email_outlined,
            label: 'Email',
          ),
        ),
      ),
    );

    // Lead's note of 22 December: the flat form control is 55 high.
    expect(_authButtonSize(tester, 'Email'), const Size(320, 55));
  });

  testWidgets('Google button uses a fixed-size painted logo, not text glyph',
      (tester) async {
    await tester.pumpWidget(
      _buildApp(
        child: GoogleSignInButton(
          onPressed: () async {},
          isLoading: false,
          colorScheme: ThemeData.light().colorScheme,
        ),
      ),
    );

    expect(
      find.byWidgetPredicate((widget) => widget is Text && widget.data == 'G'),
      findsNothing,
    );
    final googlePaint = find.descendant(
      of: find.byType(GoogleSignInButton),
      matching: find.byType(CustomPaint),
    );
    expect(
      googlePaint.evaluate().map((element) {
        final renderBox = element.renderObject! as RenderBox;
        return renderBox.size;
      }).contains(const Size(20, 20)),
      isTrue,
    );
  });

  testWidgets(
      'embedded email form offers other options at the email field edge',
      (tester) async {
    await _setSurfaceSize(tester, const Size(390, 844));

    await tester.pumpWidget(
      _buildApp(child: const SignInScreen(embedded: true)),
    );
    await tester.tap(find.text('Continue with email'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Email'), findsOneWidget);
    final emailField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Email'),
    );
    expect(emailField.focusNode?.hasFocus, isTrue);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(SignInScreen)))!;
    final showOtherOptions = find.text(l10n.authShowOtherOptions);
    expect(showOtherOptions, findsOneWidget);
    expect(find.text(l10n.commonBack), findsNothing);
    expect(
      tester.getTopLeft(showOtherOptions).dx,
      closeTo(tester.getTopLeft(find.byType(TextField).first).dx, 0.5),
    );
  });

  testWidgets('wallet method opens inline wallet flow', (tester) async {
    await _setSurfaceSize(tester, const Size(390, 844));

    await tester.pumpWidget(
      _buildApp(child: const SignInScreen(embedded: true)),
    );
    if (!AppConfig.enableWeb3) {
      expect(find.text('Use wallet'), findsNothing);
      expect(find.byType(ConnectWallet), findsNothing);
      return;
    }
    await tester.tap(find.text('Use wallet'));
    await tester.pump();

    expect(find.byType(ConnectWallet), findsOneWidget);
  });

  testWidgets('narrow mobile layout does not overflow', (tester) async {
    await _setSurfaceSize(tester, const Size(320, 640));

    await tester.pumpWidget(
      _buildApp(
        child: const SignInScreen(embedded: true),
        size: const Size(320, 640),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('auth methods render in dark and light themes', (tester) async {
    for (final themeMode in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        _buildApp(
          child: const SignInScreen(embedded: true),
          themeMode: themeMode,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with email'), findsOneWidget);
      expect(find.text('Use wallet'),
          AppConfig.enableWeb3 ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('registration alternatives use Kubus auth method buttons',
      (tester) async {
    await tester.pumpWidget(
      _buildApp(
        child: Builder(
          builder: (context) {
            final scheme = Theme.of(context).colorScheme;
            return AuthMethodsPanelRegistrationMethods(
              embedded: true,
              colorScheme: scheme,
              roles: KubusColorRoles.of(context),
              showCompactEmailForm: false,
              showInlineWalletFlow: false,
              compactLayout: true,
              enableWallet: true,
              enableEmail: true,
              enableGoogle: true,
              showAlternativeMethods: true,
              isGoogleSubmitting: false,
              showPreferredGoogleContinuation: false,
              emailFormShell: const SizedBox.shrink(),
              inlineWalletSurface: const SizedBox.shrink(),
              onShowCompactEmailForm: () {},
              onToggleAlternativeMethods: (_) {},
              onShowConnectWalletModal: () {},
              onGooglePressed: () {},
              onRevealAllRegistrationMethods: () {},
              onWebGoogleAuthResult: (_) async {},
              onWebGoogleAuthError: (_) {},
            );
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(GoogleSignInButton), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Use wallet'), findsOneWidget);
    expect(find.byType(KubusAuthMethodButton), findsWidgets);
  });

  testWidgets('registration auth method buttons share identical size',
      (tester) async {
    await tester.pumpWidget(
      _buildApp(
        child: SizedBox(
          width: 600,
          child: Builder(
            builder: (context) {
              final scheme = Theme.of(context).colorScheme;
              return AuthMethodsPanelRegistrationMethods(
                embedded: true,
                colorScheme: scheme,
                roles: KubusColorRoles.of(context),
                showCompactEmailForm: false,
                showInlineWalletFlow: false,
                compactLayout: true,
                enableWallet: true,
                enableEmail: true,
                enableGoogle: true,
                showAlternativeMethods: true,
                isGoogleSubmitting: false,
                showPreferredGoogleContinuation: false,
                emailFormShell: const SizedBox.shrink(),
                inlineWalletSurface: const SizedBox.shrink(),
                onShowCompactEmailForm: () {},
                onToggleAlternativeMethods: (_) {},
                onShowConnectWalletModal: () {},
                onGooglePressed: () {},
                onRevealAllRegistrationMethods: () {},
                onWebGoogleAuthResult: (_) async {},
                onWebGoogleAuthError: (_) {},
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    final emailSize = _authButtonSize(tester, 'Continue with email');
    final googleSize = _authButtonSize(tester, 'Continue with Google');
    final walletSize = _authButtonSize(tester, 'Use wallet');

    expect(emailSize, googleSize);
    expect(emailSize, walletSize);
    expect(emailSize.height, KubusAuthMethodMetrics.height);
  });

  test('web Google button uses the custom auth button without GIS rendering',
      () {
    final source = File('lib/widgets/google_sign_in_web_button_web.dart')
        .readAsStringSync();

    expect(source, contains('GoogleSignInButton'));
    expect(source, contains('signIn: GoogleAuthService().signIn'));
    expect(source, isNot(contains('renderButton(')));
    expect(source, isNot(contains('authenticationEvents.listen')));
    expect(source, isNot(contains('transparent activation layer')));
    expect(source, isNot(contains('Opacity(')));
    expect(source, isNot(contains('opacity: 0')));
    expect(source, isNot(contains('_KubusGoogleButtonSurface')));
  });

  test(
      'auth method panels keep Google email and wallet in the same width system',
      () {
    final signInSource =
        File('lib/screens/auth/sign_in_screen.dart').readAsStringSync();
    final panelSource =
        File('lib/widgets/auth_methods_panel_sections.dart').readAsStringSync();

    expect(signInSource, contains('GoogleSignInWebButton'));
    expect(panelSource, contains('GoogleSignInWebButton'));
    expect(
      panelSource,
      contains('crossAxisAlignment: CrossAxisAlignment.stretch'),
    );
    expect(signInSource, contains('isFullWidth: true'));
    expect(panelSource, contains('isFullWidth: true'));
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'email two-step failure shows update message in '
        '${locale.languageCode}', (tester) async {
      await setAuthFailure(403, errorCode: 'TWO_FACTOR_REQUIRED');
      final l10n = await pumpSignIn(tester, locale);
      await openEmailAndSubmit(tester, l10n);
      expect(find.text(l10n.authTwoStepNeedsUpdate), findsOneWidget);
    });

    testWidgets(
        'native Google two-step failure shows update message in '
        '${locale.languageCode}', (tester) async {
      await setAuthFailure(403, errorCode: 'TWO_FACTOR_REQUIRED');
      final l10n = await pumpSignIn(tester, locale);
      await openGoogleAndSubmit(tester, l10n);
      expect(find.text(l10n.authTwoStepNeedsUpdate), findsOneWidget);
    });

    testWidgets(
        'web Google result failure shows update message in '
        '${locale.languageCode}', (tester) async {
      await setAuthFailure(403, errorCode: 'TWO_FACTOR_REQUIRED');
      final l10n = await pumpSignIn(tester, locale);
      await submitWebGoogleResult(tester);
      expect(find.text(l10n.authTwoStepNeedsUpdate), findsOneWidget);
    });
  }

  for (final statusCode in [403, 401]) {
    testWidgets('email $statusCode keeps the existing failure message',
        (tester) async {
      await setAuthFailure(statusCode);
      final l10n = await pumpSignIn(tester, const Locale('en'));
      await openEmailAndSubmit(tester, l10n);
      // Lead's note of 22 December: a refused pair says what to do, and never
      // which of the two is wrong.
      expect(
          find.text(statusCode == 401
              ? AuthEmailSignInAlternatives.fromConfig()
                  .refusedEmailSignInMessage(l10n)
              : l10n.authEmailSignInFailed),
          findsOneWidget);
    });

    testWidgets('native Google $statusCode keeps the existing failure message',
        (tester) async {
      await setAuthFailure(statusCode);
      final l10n = await pumpSignIn(tester, const Locale('en'));
      await openGoogleAndSubmit(tester, l10n);
      expect(find.text(l10n.authGoogleSignInFailed), findsOneWidget);
    });

    testWidgets('web Google $statusCode keeps the existing failure message',
        (tester) async {
      await setAuthFailure(statusCode);
      final l10n = await pumpSignIn(tester, const Locale('en'));
      await submitWebGoogleResult(tester);
      expect(find.text(l10n.authGoogleSignInFailed), findsOneWidget);
    });
  }
}
