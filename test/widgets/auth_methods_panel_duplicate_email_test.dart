import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/locale_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:art_kubus/services/solana_wallet_service.dart';
import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise the address-only write at the real preferences platform boundary.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailRegistrationAddressStore extends InMemorySharedPreferencesStore {
  _FailRegistrationAddressStore() : super.empty();

  int failedWrites = 0;

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    if (key.startsWith('flutter.onboarding_registration_v1.')) {
      failedWrites += 1;
      throw StateError('synthetic registration hint write failure');
    }
    return super.setValue(valueType, key, value);
  }
}

Future<WalletProvider> _createSignerBackedWalletProvider() async {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  final solana = SolanaWalletService();
  final derived = await solana.derivePreferredKeyPair(mnemonic);
  solana.setActiveKeyPair(derived.hdKeyPair);
  return WalletProvider(solanaWalletService: solana, deferInit: true)
    ..setCurrentWalletAddressForTesting(derived.address);
}

Widget _buildTestApp(
  Widget child, {
  required WalletProvider walletProvider,
  ProfileProvider? profileProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(),
      ),
      ChangeNotifierProvider<LocaleProvider>(
        create: (_) => LocaleProvider(),
      ),
      ChangeNotifierProvider<WalletProvider>.value(value: walletProvider),
      ChangeNotifierProvider<ProfileProvider>.value(
        value:
            profileProvider ?? ProfileProvider(apiService: BackendApiService()),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
      routes: <String, WidgetBuilder>{
        '/verify-email': (_) =>
            const Scaffold(body: Text('verification route')),
      },
    ),
  );
}

Finder _requiredUsernameField(WidgetTester tester) {
  final l10n = AppLocalizations.of(
    tester.element(find.byType(AuthMethodsPanel)),
  )!;
  return find.widgetWithText(TextField, l10n.profileEditUsernameLabel);
}

void _installBackendMock(
  Future<http.Response> Function(http.Request request) handler,
) {
  BackendApiService().setHttpClient(MockClient(handler));
}

Future<String> _registrationDiagnostics(Future<void> Function() submit) async {
  final messages = <String>[];
  final previous = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) messages.add(message);
  };
  try {
    await submit();
    return messages.join();
  } finally {
    debugPrint = previous;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/register/email') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': false,
            'error': 'User already exists. Please login instead.',
          }),
          409,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
  });

  tearDown(() {
    final api = BackendApiService();
    api.setAuthTokenForTesting(null);
    api.setHttpClient(
      MockClient((_) async {
        return http.Response(
          jsonEncode(<String, dynamic>{'success': false}),
          404,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
  });

  testWidgets(
      'duplicate email registration shows error, stays on form, and clears loading',
      (tester) async {
    var verificationTriggered = false;
    final walletProvider = await _createSignerBackedWalletProvider();

    await tester.pumpWidget(
      _buildTestApp(
        AuthMethodsPanel(
          embedded: true,
          onVerificationRequired: (_) => verificationTriggered = true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'duplicate@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );
    final password = find.widgetWithText(TextField, 'Password');
    final showPassword = find.byWidgetPredicate(
      (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.eye,
    );
    await tester.tap(showPassword.first);
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isFalse);

    final submitLabel = find.text('Continue with email');
    expect(submitLabel, findsWidgets);
    final diagnostics = await _registrationDiagnostics(() async {
      await tester.tap(submitLabel.last);
      await tester.pump();
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
    expect(diagnostics, isNot(contains('duplicate@example.com')));
    expect(diagnostics, isNot(contains('Pass1234A')));

    expect(
      find.text('An account with this email already exists. Sign in instead.'),
      findsOneWidget,
    );
    final returnedPassword = tester.widget<TextField>(password);
    expect(returnedPassword.controller!.text, 'Pass1234A');
    expect(returnedPassword.obscureText, isTrue);
    expect(verificationTriggered, isFalse);
    expect(find.textContaining('Working'), findsNothing);
  });

  for (final hostKeepsForm in [false, true]) {
    testWidgets(
        hostKeepsForm
            ? 'a host that keeps its own form is left to do so'
            : 'an accepted registration is remembered on this device',
        (tester) async {
      _installBackendMock((request) async => http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': {
              'requiresEmailVerification': true,
              'emailVerificationSent': true,
              'user': {'userId': 'acc-new', 'email': 'new@example.com'},
            },
          }),
          201,
          headers: <String, String>{'content-type': 'application/json'}));
      String? toConfirm;
      await tester.pumpWidget(_buildTestApp(
        AuthMethodsPanel(
          embedded: true,
          onEmailRegistrationCaptured: hostKeepsForm ? (_) async {} : null,
          onVerificationRequired: (email) => toConfirm = email,
        ),
        walletProvider: await _createSignerBackedWalletProvider(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with email').first);
      await tester.pump(const Duration(milliseconds: 300));
      for (final (label, value) in [
        ('Email', 'New@example.com'),
        ('Password', 'Pass1234A'),
        ('Confirm password', 'Pass1234A'),
      ]) {
        await tester.enterText(find.widgetWithText(TextField, label), value);
      }
      await tester.tap(find.text('Continue with email').last);
      await tester.pump();
      await tester.pumpAndSettle(const Duration(seconds: 1));

      expect(toConfirm, 'New@example.com');
      final prefs = await SharedPreferences.getInstance();
      expect(
        OnboardingStateService.pendingVerificationEmailSync(prefs,
            accountKey: 'acc-new', signedInEmail: 'new@example.com'),
        hostKeepsForm ? isNull : 'new@example.com',
      );
    });
  }

  testWidgets(
      'an accepted registration reaches verification when its local address write fails',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() async => tester.binding.setSurfaceSize(null));
    final store = _FailRegistrationAddressStore();
    SharedPreferencesStorePlatform.instance = store;
    _installBackendMock((request) async => http.Response(
        jsonEncode(<String, dynamic>{
          'success': true,
          'data': {
            'requiresEmailVerification': true,
            'emailVerificationSent': true,
            'user': {
              'userId': 'acc-local-write-failed',
              'email': 'new@example.test'
            },
          },
        }),
        201,
        headers: const {'content-type': 'application/json'}));
    final walletProvider = await _createSignerBackedWalletProvider();
    addTearDown(walletProvider.dispose);
    await tester.pumpWidget(_buildTestApp(
      const AuthMethodsPanel(),
      walletProvider: walletProvider,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with email').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'new@example.test',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );
    await tester.tap(find.text('Continue with email').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    final l10n = AppLocalizations.of(
      tester.element(find.text('verification route')),
    )!;
    expect(store.failedWrites, 1);
    expect(find.text('verification route'), findsOneWidget);
    expect(find.byType(AuthMethodsPanel), findsNothing);
    expect(find.text(l10n.authRegistrationFailed), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(
      prefs.getKeys().where(
            (key) => key.startsWith('onboarding_registration_v1.'),
          ),
      isEmpty,
    );
    expect(
      OnboardingStateService.pendingVerificationEmailSync(
        prefs,
        accountKey: 'acc-local-write-failed',
        signedInEmail: 'new@example.test',
      ),
      isNull,
    );
  });

  testWidgets('an existing account asks to sign in first, not a bare failure',
      (tester) async {
    _installBackendMock((request) async => http.Response(
        jsonEncode(<String, dynamic>{
          'success': false,
          'errorCode': 'REAUTH_REQUIRED',
        }),
        401,
        headers: <String, String>{'content-type': 'application/json'}));
    var verificationTriggered = false;
    await tester.pumpWidget(_buildTestApp(
      AuthMethodsPanel(
        embedded: true,
        onVerificationRequired: (_) => verificationTriggered = true,
      ),
      walletProvider: await _createSignerBackedWalletProvider(),
    ));
    await tester.pumpAndSettle();
    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump(const Duration(milliseconds: 300));
    }
    for (final (label, value) in [
      ('Email', 'existing@example.com'),
      ('Password', 'Pass1234A'),
      ('Confirm password', 'Pass1234A'),
    ]) {
      await tester.enterText(find.widgetWithText(TextField, label), value);
    }
    await tester.tap(find.text('Continue with email').last);
    await tester.pump();
    await tester.pumpAndSettle(const Duration(seconds: 1));

    final l =
        AppLocalizations.of(tester.element(find.byType(AuthMethodsPanel)))!;
    expect(find.text(l.authSignInFirstForEmail), findsOneWidget);
    expect(find.text(l.authRegistrationFailed), findsNothing);
    expect(verificationTriggered, isFalse);
  });

  testWidgets(
      'embedded email registration shows username field when required for onboarding',
      (tester) async {
    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        const AuthMethodsPanel(
          embedded: true,
          requireUsernameForEmailRegistration: true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    final username = _requiredUsernameField(tester);
    final l10n =
        AppLocalizations.of(tester.element(find.byType(AuthMethodsPanel)))!;
    expect(username, findsOneWidget);
    expect(
      tester.widget<TextField>(username).decoration?.labelText,
      l10n.profileEditUsernameLabel,
    );
    expect(
      tester.widget<TextField>(username).decoration?.hintText,
      l10n.profileEditUsernameHint,
    );
  });

  testWidgets(
      'embedded email registration blocks submit when required username is missing',
      (tester) async {
    var verificationTriggered = false;
    final walletProvider = await _createSignerBackedWalletProvider();

    await tester.pumpWidget(
      _buildTestApp(
        AuthMethodsPanel(
          embedded: true,
          requireUsernameForEmailRegistration: true,
          onVerificationRequired: (_) => verificationTriggered = true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'required-username@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );

    final submit = find.text('Continue with email');
    await tester.tap(submit.last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Username is required'), findsOneWidget);
    expect(verificationTriggered, isFalse);
    expect(find.textContaining('Working'), findsNothing);
  });

  testWidgets(
      'embedded email registration blocks submit when username is too short',
      (tester) async {
    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        const AuthMethodsPanel(
          embedded: true,
          requireUsernameForEmailRegistration: true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'short-username@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );
    await tester.enterText(
      _requiredUsernameField(tester),
      'ab',
    );

    await tester.tap(find.text('Continue with email').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Username must be at least 3 characters'), findsOneWidget);
  });

  testWidgets(
      'embedded email registration blocks submit when username is too long',
      (tester) async {
    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        const AuthMethodsPanel(
          embedded: true,
          requireUsernameForEmailRegistration: true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'long-username@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );
    await tester.enterText(
      _requiredUsernameField(tester),
      List<String>.filled(51, 'a').join(),
    );

    await tester.tap(find.text('Continue with email').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
        find.text('Username must be 50 characters or fewer'), findsOneWidget);
  });

  testWidgets('duplicate username shows explicit username taken message',
      (tester) async {
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/register/email') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': false,
            'error': 'Username already taken.',
            'errorCode': 'USERNAME_ALREADY_TAKEN',
          }),
          409,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        const AuthMethodsPanel(
          embedded: true,
          requireUsernameForEmailRegistration: true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'duplicate-username@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );
    await tester.enterText(
      _requiredUsernameField(tester),
      'taken_name',
    );

    final submit = find.text('Continue with email');
    await tester.tap(submit.last);
    await tester.pump();
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(find.text('Username already taken'), findsWidgets);
  });

  testWidgets('register form exposes show-password icons', (tester) async {
    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        const AuthMethodsPanel(
          embedded: true,
          requireUsernameForEmailRegistration: true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(
        find.byWidgetPredicate(
            (w) => w is KubusIcon && w.glyph == KubusGlyph.eye),
        findsAtLeast(2));
  });

  testWidgets(
      'embedded verification step hides shown registration passwords and keeps their text',
      (tester) async {
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/register/email') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'user': <String, dynamic>{'id': 'account-verification'},
              'emailVerificationSent': true,
              'requiresEmailVerification': true,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    var verificationTriggered = false;
    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        AuthMethodsPanel(
          embedded: true,
          onVerificationRequired: (_) => verificationTriggered = true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pumpAndSettle();
    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'verification@example.com',
    );
    final password = find.widgetWithText(TextField, 'Password');
    final confirmation = find.widgetWithText(TextField, 'Confirm password');
    await tester.enterText(password, 'Pass1234A');
    await tester.enterText(confirmation, 'Pass1234A');
    await tester.tap(find
        .byWidgetPredicate(
          (widget) => widget is KubusIcon && widget.glyph == KubusGlyph.eye,
        )
        .first);
    await tester.pump();
    expect(
        tester
            .widget<EditableText>(find.descendant(
              of: password,
              matching: find.byType(EditableText),
            ))
            .obscureText,
        isFalse);

    final diagnostics = await _registrationDiagnostics(() async {
      await tester.ensureVisible(find.text('Continue with email').last);
      await tester.tap(find.text('Continue with email').last);
      await tester.pump();
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
    expect(diagnostics, isNot(contains('verification@example.com')));
    expect(diagnostics, isNot(contains('Pass1234A')));

    expect(verificationTriggered, isTrue);
    expect(tester.widget<TextField>(password).controller?.text, 'Pass1234A');
    expect(
        tester.widget<TextField>(confirmation).controller?.text, 'Pass1234A');
    expect(
      tester
          .widget<EditableText>(find.descendant(
            of: password,
            matching: find.byType(EditableText),
          ))
          .obscureText,
      isTrue,
    );
    expect(
      tester
          .widget<EditableText>(find.descendant(
            of: confirmation,
            matching: find.byType(EditableText),
          ))
          .obscureText,
      isTrue,
    );
  });

  testWidgets('standalone register surfaces duplicate username message',
      (tester) async {
    _installBackendMock((request) async {
      if (request.url.path == '/api/auth/register/email') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'success': false,
            'error': 'Username already taken.',
            'errorCode': 'USERNAME_ALREADY_TAKEN',
          }),
          409,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'success': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });

    final walletProvider = await _createSignerBackedWalletProvider();
    await tester.pumpWidget(
      _buildTestApp(
        const AuthMethodsPanel(
          requireUsernameForEmailRegistration: true,
        ),
        walletProvider: walletProvider,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final expandEmail = find.text('Continue with email');
    if (expandEmail.evaluate().isNotEmpty) {
      await tester.ensureVisible(expandEmail.first);
      await tester.pump();
      await tester.tap(expandEmail.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'standalone-duplicate@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'Pass1234A',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      'Pass1234A',
    );
    await tester.enterText(
      _requiredUsernameField(tester),
      'taken_name',
    );

    await tester.ensureVisible(find.text('Continue with email').last);
    await tester.pump();
    await tester.tap(find.text('Continue with email').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Username already taken'), findsWidgets);
  });
}
